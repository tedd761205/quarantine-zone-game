extends SceneTree

func _initialize() -> void:
	var game_source := FileAccess.get_file_as_string("res://scripts/game.gd")
	var player_source := FileAccess.get_file_as_string("res://scripts/player.gd")
	var hud_source := FileAccess.get_file_as_string("res://scripts/mobile_hud.gd")
	var infected_source := FileAccess.get_file_as_string("res://scripts/infected.gd")
	var pickup_source := FileAccess.get_file_as_string("res://scripts/pickup.gd")
	if game_source.is_empty() or player_source.is_empty() or hud_source.is_empty() or infected_source.is_empty() or pickup_source.is_empty():
		push_error("MANUAL_FIRE_INPUT_TEST_FAILED: required scripts could not be read")
		quit(1)
		return

	var checks := {
		"space routed through game manager": 'request_player_jump()' in game_source,
		"mouse routed through game manager": 'request_player_fire", "mouse_left"' in player_source,
		"desktop button routed through game manager": 'request_player_fire", "desktop_fire_button"' in hud_source,
		"touch fire routed through game manager": 'request_player_fire", "touch_fire"' in hud_source,
		"duplicate player key handler removed": not 'func _input(event: InputEvent) -> void:' in player_source,
		"fire request telemetry includes build identity": '_telemetry_enqueue_event("PLAYER_FIRE_REQUEST"' in game_source and '"build_id": GAME_BUILD_ID' in game_source,
		"AUTO fire gate reuses the weapon aim-assist target": 'func _autopilot_get_center_ray_aim_assist_target()' in game_source and 'var ray_target := _autopilot_get_center_ray_aim_assist_target()' in game_source,
		"AUTO no longer blocks shots with the old dual strict camera gate": not 'if not _autopilot_camera_aim_aligned() or not _autopilot_camera_ray_tracks_target(target):' in game_source,
		"manual input remains blocked while AUTO owns controls": 'elif autopilot_enabled and not autopilot_authorized:' in game_source,
		"AUTO combat explicitly authorizes its own firing request": 'request_player_fire("autopilot_combat", true)' in game_source,
		"navigation camera turn rate is comfort-limited": 'const AUTOPILOT_NAV_CAMERA_TURN_RATE := 0.36' in game_source and '_autopilot_turn_camera_toward(desired_yaw, AUTOPILOT_NAV_CAMERA_TURN_RATE * delta)' in game_source,
		"combat camera aim is comfort-limited": 'const AUTOPILOT_COMBAT_CAMERA_TURN_RATE := 0.50' in game_source and '_autopilot_turn_camera_toward(desired_yaw, AUTOPILOT_COMBAT_CAMERA_TURN_RATE * maxf(delta, 0.001))' in game_source,
		"manual camera sensitivity is user-adjustable": 'relative_motion.x * 0.0026 * camera_turn_sensitivity' in game_source and 'relative_motion.y * 0.0011 * camera_turn_sensitivity' in game_source,
		"camera uses a narrower comfort FOV": 'const COMFORT_CAMERA_FOV := 56.0' in game_source and 'camera.fov = COMFORT_CAMERA_FOV' in game_source,
		"browser navigation favors the previous steering direction": 'func _autopilot_browser_direction_score' in game_source and game_source.count('_autopilot_browser_direction_score(candidate_direction, desired_direction)') >= 2,
		"camera distance and AUTO target-lock smoothness are configurable": 'camera_comfort_distance' in game_source and 'lerpf(22.0, 2.7, camera_auto_turn_smoothness)' in game_source and 'current_forward.slerp(desired_forward, look_blend)' in game_source,
		"camera settings persist independently from campaign progress": 'CAMERA_SETTINGS_PATH := "user://quarantine_camera_settings.cfg"' in game_source and 'settings.save(CAMERA_SETTINGS_PATH)' in game_source,
		"pause menu exposes camera comfort controls": 'CameraComfortSettingsPanel' in hud_source and 'CameraDistanceSlider' in hud_source and 'CameraSensitivitySlider' in hud_source and 'CameraAutoSmoothnessSlider' in hud_source,
		"AUTO character turn rate is calmer while manual turn rate remains unchanged": 'var turn_rate := 6.5 if is_sprinting else 9.0' in player_source and 'turn_rate = 3.2 if is_sprinting else 4.0' in player_source and 'turn_rate = 6.0 if autopilot_turning_mode else 11.0' in player_source,
		"telemetry session starts in normal play": game_source.find("_setup_remote_telemetry()\n\t_telemetry_start_session()") >= 0,
		"AUTO does not replace the existing telemetry session": 'if telemetry_session_id.is_empty():\n\t\t_telemetry_start_session()' in game_source,
		"telemetry sends while AUTO is off": 'if not telemetry_enabled:\n\t\treturn\n\tvar now_usec' in game_source,
		"browser profile preserves native-resolution rendering and disables glow": 'const BROWSER_3D_RENDER_SCALE := 1.0' in game_source and 'const BROWSER_MIN_3D_RENDER_SCALE := 1.0' in game_source and 'const BROWSER_MAX_3D_RENDER_SCALE := 1.0' in game_source and 'environment.glow_enabled = false' in game_source and 'browser_viewport.scaling_3d_scale = BROWSER_3D_RENDER_SCALE' in game_source,
		"browser scene uses a smaller detail and local-light budget": 'const BROWSER_DETAIL_VISIBLE_RADIUS := 9.5' in game_source and 'const BROWSER_MAX_ACTIVE_POINT_LIGHTS := 1' in game_source and 'const BROWSER_IMPORTED_ENVIRONMENT_MODELS: Array[String] = []' in game_source,
		"infected crowd separation is throttled and cached": 'const PACK_SEPARATION_REFRESH_INTERVAL := 0.24' in infected_source and 'cached_pack_separation_vector' in infected_source and '_get_pack_separation_vector(delta)' in infected_source,
		"browser render resolution remains native and is never reduced under load": 'const BROWSER_MIN_3D_RENDER_SCALE := 1.0' in game_source and 'const BROWSER_MAX_3D_RENDER_SCALE := 1.0' in game_source and 'const BROWSER_RENDER_SCALE_STEP_DOWN := 0.0' in game_source and 'func _update_browser_performance_budget(_delta: float)' in game_source and 'restored_native_3d_scale' in game_source,
		"infected obstacle avoidance caches exclusions and limits active probing": 'const PACK_OBSTACLE_REFRESH_INTERVAL := 0.30' in infected_source and 'const PACK_OBSTACLE_EXCLUSION_REFRESH_INTERVAL := 0.85' in infected_source and 'const PACK_OBSTACLE_ACTIVE_RADIUS := 16.0' in infected_source and 'obstacle_ray_query_count += 1' in infected_source,
		"HUD custom drawing redraws only for animated markers or changed touch input": 'last_drawn_joystick_vector' in hud_source and 'if touch_input_layout and not joystick_vector.is_equal_approx(last_drawn_joystick_vector):' in hud_source and 'if hit_marker_timer > 0.0:' in hud_source,
		"off-screen Web infected stop updating their rig animation": 'const BROWSER_ANIMATION_ALWAYS_ACTIVE_DISTANCE := 3.8' in infected_source and 'const BROWSER_ANIMATION_LOD_INTERVAL := 0.40' in infected_source and 'func _should_animate_in_browser() -> bool:' in infected_source and 'func _update_browser_animation_lod(delta: float)' in infected_source and 'rigged_animation_player.set_process(should_animate)' in infected_source and '_update_browser_animation_lod(delta)' in infected_source,
		"death animation is re-enabled after off-screen animation sleep": 'rigged_animation_player.set_process(true)' in infected_source and '_play_rigged_animation("Death")' in infected_source,
		"pickup fallback polling is throttled and not duplicated per pickup": 'const PICKUP_POLL_INTERVAL := 0.12' in player_source and 'pickup_poll_accumulator >= PICKUP_POLL_INTERVAL' in player_source and 'get_nodes_in_group("player")' not in pickup_source,
		"performance heartbeat captures manual and AUTO DEMO play": 'telemetry_heartbeat_accumulator >= 5.0' in game_source and '"autopilot": autopilot_enabled' in game_source and '"frame_gap_ms": telemetry_last_frame_gap_ms' in game_source and '_telemetry_enqueue_event("PERF_SAMPLE"' in game_source,
		"space is routed to jumping while mouse click remains the firing control": 'request_player_jump()' in game_source and 'request_player_fire("keyboard_space")' not in game_source and '_add_mouse_action("fire", MOUSE_BUTTON_LEFT)' in game_source,
		"desktop crouch is mapped to Ctrl": '_add_key_action("crouch", KEY_CTRL)' in game_source,
		"player jump uses a buffered upward impulse": 'func request_jump() -> void:' in player_source and 'velocity.y = JUMP_VELOCITY' in player_source,
		"crouch changes collision height and movement speed": 'CROUCH_CAPSULE_HEIGHT := 1.12' in player_source and 'CROUCH_SPEED_MULTIPLIER := 0.58' in player_source and 'func _can_stand_up() -> bool:' in player_source,
		"crouch firing improves shotgun grouping and reduces weapon recoil": 'CROUCH_SHOT_SPREAD_MULTIPLIER := 0.68' in player_source and 'var crouch_stability := CROUCH_SHOT_SPREAD_MULTIPLIER if is_crouching else 1.0' in player_source and 'var recoil_amount := 0.18 * (0.72 if is_crouching else 1.0)' in player_source,
		"jump landing produces a brief recoverable posture response": 'func _register_landing_feedback(vertical_speed: float) -> void:' in player_source and 'if not was_on_floor and is_on_floor():' in player_source and 'LANDING_SQUASH_DURATION := 0.16' in player_source,
		"low obstacle vault requires clearance tests and a safe floor landing": 'func _try_low_obstacle_vault(direction: Vector3) -> bool:' in player_source and 'test_move(global_transform, Vector3.UP * LOW_VAULT_LIFT' in player_source and 'test_move(raised_transform, forward * LOW_VAULT_FORWARD_DISTANCE' in player_source and 'landing_collision.get_normal().y < 0.70' in player_source and 'const LOW_VAULT_LIFT := 0.98' in player_source,
		"tactical dodge has a cooldown, grounded gate, and collision-resolved horizontal impulse": 'func request_dodge(direction: Vector3 = Vector3.ZERO) -> void:' in player_source and 'DODGE_COOLDOWN := 1.10' in player_source and 'current_horizontal = Vector2(dodge_direction.x, dodge_direction.z) * DODGE_SPEED' in player_source and 'Input.is_action_just_pressed("dodge")' in player_source,
		"desktop and mobile expose the dodge action": '_add_key_action("dodge", KEY_ALT)' in game_source and 'request_player_dodge' in game_source and 'DODGE' in hud_source,
		"crouch lowers the camera and aim target without changing global camera FOV": 'var stance_camera_drop := 0.24 if player_crouched else 0.0' in game_source and 'var look_height := COMFORT_CAMERA_LOOK_HEIGHT - stance_camera_drop * 0.78' in game_source,
		"mobile HUD has touch jump and hold-to-crouch controls": 'request_player_jump' in hud_source and 'crouch_touch = event.index' in hud_source and 'crouch_touch = -1' in hud_source and '"crouch", 1.0 if crouch_touch >= 0 else 0.0' in hud_source
	}
	for check_name in checks:
		if not bool(checks[check_name]):
			push_error("MANUAL_FIRE_INPUT_TEST_FAILED: %s" % check_name)
			quit(1)
			return
	print("PLAYER_MOVEMENT_AND_FIRE_INPUT_OK: jump, crouch, mouse fire, and AUTO input routing are covered")
	quit(0)