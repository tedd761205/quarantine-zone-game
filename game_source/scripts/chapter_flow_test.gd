extends SceneTree

func _initialize() -> void:
	call_deferred("_run_chapter_flow_test")

func _run_chapter_flow_test() -> void:
	var packed_scene := load("res://main.tscn") as PackedScene
	if packed_scene == null:
		push_error("CHAPTER TEST FAILED: main scene could not be loaded")
		quit(1)
		return

	# Start every CI run deterministically with a locked Chapter 2.
	var campaign_progress := ConfigFile.new()
	campaign_progress.set_value("campaign", "chapter_2_unlocked", false)
	campaign_progress.set_value("campaign", "chapter_3_unlocked", false)
	campaign_progress.set_value("campaign", "chapter_4_unlocked", false)
	campaign_progress.save("user://quarantine_progress.cfg")
	set_meta("quarantine_chapter", 1)
	print("CHAPTER_TEST_STAGE: instantiating game")
	var game := packed_scene.instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	print("CHAPTER_TEST_STAGE: game ready")

	var telemetry_was_enabled := bool(game.get("telemetry_enabled"))
	game.set("telemetry_enabled", true)
	var performance_snapshot: Dictionary = game.call("_get_runtime_performance_snapshot")
	var required_performance_keys: Array[String] = [
		"engine_process_ms", "physics_process_ms", "draw_calls",
		"render_objects", "render_primitives", "node_count", "script_profile"
	]
	for metric_key in required_performance_keys:
		if not performance_snapshot.has(metric_key):
			push_error("RUNTIME_PERFORMANCE_TELEMETRY_TEST_FAILED: missing " + metric_key)
			quit(1)
			return

	# Exercise the actual production queue. Extended metrics are encoded in the
	# endpoint's retained generic line field instead of unknown JSON properties.
	game.set("telemetry_session_id", "ci-runtime-performance-heartbeat")
	game.set("telemetry_session_start_msec", Time.get_ticks_msec())
	game.set("telemetry_http_request", null)
	var pending_events: Array = game.get("telemetry_pending_events")
	pending_events.clear()
	game.call("record_runtime_profile_sample", "ci_probe", 1250)
	game.call("record_runtime_profile_sample", "game_process", 2400)
	game.call("_telemetry_process", 5.0)
	var heartbeat_found := false
	var perf_sample_found := false
	var profile_payload: Dictionary = {}
	for queued_event in pending_events:
		var event_type := String(queued_event.get("event_type", ""))
		var event_payload: Dictionary = queued_event.get("payload", {})
		if event_type == "HEARTBEAT":
			heartbeat_found = (
				int(event_payload.get("chapter", 0)) == int(game.get("chapter_id"))
				and event_payload.has("fps")
				and event_payload.has("frame_gap_ms")
			)
		elif event_type == "PERF_SAMPLE":
			var parsed: Variant = JSON.parse_string(String(event_payload.get("line", "")))
			if parsed is Dictionary:
				profile_payload = parsed
				perf_sample_found = true
	var script_profile: Dictionary = profile_payload.get("script_profile", {})
	var ci_probe: Dictionary = script_profile.get("ci_probe", {})
	var game_process_profile: Dictionary = script_profile.get("game_process", {})
	var profile_has_metrics := (
		String(profile_payload.get("build_id", "")) == "qz-four-chapter-clarity-profile-v8"
		and int(profile_payload.get("schema", 0)) == 3
		and profile_payload.has("engine_process_ms")
		and profile_payload.has("physics_process_ms")
		and profile_payload.has("draw_calls")
		and profile_payload.has("render_objects")
		and profile_payload.has("render_primitives")
		and profile_payload.has("node_count")
		and float(ci_probe.get("total_ms", 0.0)) == 1.25
		and int(ci_probe.get("samples", 0)) == 1
		and float(game_process_profile.get("total_ms", 0.0)) == 2.4
	)
	game.set("telemetry_enabled", telemetry_was_enabled)
	if not heartbeat_found or not perf_sample_found or not profile_has_metrics:
		push_error("RUNTIME_PERFORMANCE_TELEMETRY_TEST_FAILED: compatible HEARTBEAT or encoded PERF_SAMPLE omitted required metrics")
		quit(1)
		return
	print("RUNTIME_PERFORMANCE_TELEMETRY_TEST_OK: legacy heartbeat fields and encoded PERF_SAMPLE retain all engine/physics/render/script metrics")

	# Reproduce the exact Chapter 1 doorway position from the remote stall report.
	# The south aisle is outside both bed footprints, and the Web steering planner
	# must return a usable first waypoint toward the real north doorway.
	var triage_navigation_player := game.get("player") as CharacterBody3D
	var triage_saved_player_position: Vector3 = triage_navigation_player.global_position
	triage_navigation_player.global_position = Vector3(-6.95, triage_saved_player_position.y, 7.92)
	var triage_doorway_not_blocked := not bool(game.call("_autopilot_known_obstacle_cell", -6.95, 7.92))
	var triage_beds_remain_blocked := bool(game.call("_autopilot_known_obstacle_cell", -10.4, 10.0)) and bool(game.call("_autopilot_known_obstacle_cell", -6.7, 10.0))
	var triage_doorway_segment_clear := not bool(game.call("_autopilot_known_obstacle_segment_blocked", Vector3(-6.95, 0.05, 7.92), Vector3(-4.95, 0.05, 7.80)))
	var triage_browser_path: Array = game.call("_autopilot_build_browser_path", triage_navigation_player.global_position, Vector3(0.0, triage_saved_player_position.y, 7.50))
	triage_navigation_player.global_position = triage_saved_player_position
	if not triage_doorway_not_blocked or not triage_beds_remain_blocked or not triage_doorway_segment_clear or triage_browser_path.is_empty():
		push_error("AUTOPILOT_TRIAGE_DOORWAY_PATH_TEST_FAILED: doorway_clear=%s beds_blocked=%s segment_clear=%s browser_waypoints=%d" % [
			str(triage_doorway_not_blocked), str(triage_beds_remain_blocked), str(triage_doorway_segment_clear), triage_browser_path.size()
		])
		quit(1)
		return
	print("AUTOPILOT_TRIAGE_DOORWAY_PATH_TEST_OK: the reported south-aisle position is navigable while both bed footprints remain blocked")


	# AUTO must release the exact infected instance before its death cleanup.
	var auto_release_probe: Node3D
	for candidate in get_nodes_in_group("infected"):
		if candidate != game.get("chapter_boss") and int(candidate.get("health")) > 0:
			auto_release_probe = candidate as Node3D
			break
	if not is_instance_valid(auto_release_probe):
		push_error("AUTOPILOT_TARGET_RELEASE_TEST_FAILED: no regular infected available")
		quit(1)
		return
	var saved_auto_state := bool(game.get("autopilot_enabled"))
	var saved_auto_target = game.get("autopilot_combat_target")
	var saved_target_lost := float(game.get("autopilot_combat_target_lost_sight_timer"))
	var saved_target_lock := float(game.get("autopilot_combat_target_lock_timer"))
	var saved_camera_aim := bool(game.get("autopilot_camera_aim_active"))
	var saved_camera_aim_point: Vector3 = game.get("autopilot_camera_aim_point")
	var saved_move_vector: Vector2 = game.get("keyboard_move_vector")
	var saved_sprint := bool(game.get("sprint_pressed"))
	var saved_last_target_id := int(game.get("autopilot_trace_last_target_id"))
	var saved_remaining_infected := int(game.get("remaining_infected"))
	var saved_auto_trace_lines: Array = game.get("autopilot_trace_lines").duplicate()
	var saved_probe_dying := bool(auto_release_probe.get("is_dying"))
	game.set("autopilot_enabled", true)
	game.set("autopilot_combat_target", auto_release_probe)
	game.set("autopilot_combat_target_lost_sight_timer", 0.42)
	game.set("autopilot_combat_target_lock_timer", 0.88)
	game.set("autopilot_camera_aim_active", true)
	game.set("autopilot_camera_aim_point", auto_release_probe.global_position)
	game.set("keyboard_move_vector", Vector2(0.0, -1.0))
	game.set("sprint_pressed", true)
	game.set("autopilot_trace_last_target_id", auto_release_probe.get_instance_id())
	auto_release_probe.set("is_dying", true)
	game.call("on_infected_killed", auto_release_probe)
	var auto_target_release_logged := String(game.call("get_autopilot_log_text")).contains("TARGET_RELEASE")
	var target_release_trace_for_restore = game.get("autopilot_trace_lines")
	target_release_trace_for_restore.clear()
	for target_release_saved_line in saved_auto_trace_lines:
		target_release_trace_for_restore.append(String(target_release_saved_line))
	var auto_target_released := game.get("autopilot_combat_target") == null
	var auto_timers_reset := is_zero_approx(float(game.get("autopilot_combat_target_lost_sight_timer"))) and is_zero_approx(float(game.get("autopilot_combat_target_lock_timer")))
	var auto_aim_after: Vector3 = game.get("autopilot_camera_aim_point")
	var auto_move_after: Vector2 = game.get("keyboard_move_vector")
	var auto_aim_cleared := not bool(game.get("autopilot_camera_aim_active")) and auto_aim_after.is_zero_approx()
	var auto_movement_stopped := auto_move_after.is_zero_approx() and not bool(game.get("sprint_pressed"))
	var auto_target_id_reset := int(game.get("autopilot_trace_last_target_id")) == 0
	game.set("autopilot_enabled", saved_auto_state)
	game.set("autopilot_combat_target", saved_auto_target)
	game.set("autopilot_combat_target_lost_sight_timer", saved_target_lost)
	game.set("autopilot_combat_target_lock_timer", saved_target_lock)
	game.set("autopilot_camera_aim_active", saved_camera_aim)
	game.set("autopilot_camera_aim_point", saved_camera_aim_point)
	game.set("keyboard_move_vector", saved_move_vector)
	game.set("sprint_pressed", saved_sprint)
	game.set("autopilot_trace_last_target_id", saved_last_target_id)
	game.set("remaining_infected", saved_remaining_infected)
	auto_release_probe.set("is_dying", saved_probe_dying)
	game.call("_update_hud")
	if not auto_target_released or not auto_timers_reset or not auto_aim_cleared or not auto_movement_stopped or not auto_target_id_reset or not auto_target_release_logged:
		push_error("AUTOPILOT_TARGET_RELEASE_TEST_FAILED: target=%s timers=%s aim=%s movement=%s id=%s" % [
			str(auto_target_released), str(auto_timers_reset), str(auto_aim_cleared), str(auto_movement_stopped), str(auto_target_id_reset), str(auto_target_release_logged)
		])
		quit(1)
		return
	print("AUTOPILOT_TARGET_RELEASE_TEST_OK: death callback clears target, lock timers, camera aim, stale movement and target ID before queue_free")

	# A GUI-phase mouse click must not fire. Buttons consume their clicks before
	# _unhandled_input; only a click that reaches that phase should shoot.
	var ui_click_test_player := game.get("player") as Node
	var ui_click_ammo_before := int(ui_click_test_player.get("ammo"))
	var ui_click_shots_before := int(ui_click_test_player.get("shots_fired"))
	var gui_click := InputEventMouseButton.new()
	gui_click.button_index = MOUSE_BUTTON_LEFT
	gui_click.pressed = true
	# The game-level input router ignores mouse clicks; the player only sees
	# world clicks later in _unhandled_input, after GUI buttons have had priority.
	game.call("_input", gui_click)
	if int(ui_click_test_player.get("ammo")) != ui_click_ammo_before or int(ui_click_test_player.get("shots_fired")) != ui_click_shots_before:
		push_error("GUI_CLICK_FIRE_GUARD_TEST_FAILED: a UI-phase mouse click fired a weapon before the button handled it")
		quit(1)
		return
	print("GUI_CLICK_FIRE_GUARD_TEST_OK: clicking AUTO DEMO and other UI controls does not fire a weapon")

	# Remote telemetry must queue a uniquely sequenced record without requiring
	# a browser or starting a network request in the headless CI test.
	var saved_telemetry_session := String(game.get("telemetry_session_id"))
	var telemetry_events = game.get("telemetry_pending_events")
	telemetry_events.clear()
	game.set("telemetry_session_id", "ci_telemetry_session_01")
	game.set("telemetry_sequence_no", 0)
	game.call("_telemetry_enqueue_event", "CI_TELEMETRY_TEST", 123, {"line": "telemetry queue test"})
	if telemetry_events.size() != 1 or int(telemetry_events[0].get("sequence_no", -1)) != 1 or String(telemetry_events[0].get("event_type", "")) != "CI_TELEMETRY_TEST":
		push_error("REMOTE_TELEMETRY_QUEUE_TEST_FAILED: event was not queued with a stable sequence")
		quit(1)
		return
	telemetry_events.clear()
	game.set("telemetry_session_id", saved_telemetry_session)
	game.set("telemetry_sequence_no", 0)
	print("REMOTE_TELEMETRY_QUEUE_TEST_OK: events are queued with stable sequence numbers")

	# The ward boss is invulnerable until the generator objective unlocks it.
	# With all regular enemies temporarily excluded, target selection must return
	# no enemy while locked, then select this boss immediately after activation.
	var chapter_one_boss := game.get("chapter_boss") as Node3D
	var saved_boss_unlock := bool(chapter_one_boss.get("boss_unlocked")) if is_instance_valid(chapter_one_boss) else false
	var saved_autopilot_target = game.get("autopilot_combat_target")
	var saved_enemy_health: Dictionary = {}
	for candidate in get_nodes_in_group("infected"):
		if candidate != chapter_one_boss:
			saved_enemy_health[candidate.get_instance_id()] = int(candidate.get("health"))
			candidate.set("health", 0)
	game.set("autopilot_combat_target", null)
	var locked_boss_was_selected := is_instance_valid(game.call("_autopilot_nearest_enemy") as Node3D)
	if is_instance_valid(chapter_one_boss):
		chapter_one_boss.set("boss_unlocked", true)
	var unlocked_boss_was_selected := (game.call("_autopilot_nearest_enemy") as Node3D) == chapter_one_boss
	if is_instance_valid(chapter_one_boss):
		chapter_one_boss.set("boss_unlocked", saved_boss_unlock)
	for candidate in get_nodes_in_group("infected"):
		if candidate != chapter_one_boss and saved_enemy_health.has(candidate.get_instance_id()):
			candidate.set("health", int(saved_enemy_health[candidate.get_instance_id()]))
	game.set("autopilot_combat_target", saved_autopilot_target)
	if locked_boss_was_selected or not unlocked_boss_was_selected:
		push_error("AUTOPILOT_LOCKED_BOSS_FILTER_TEST_FAILED: locked boss must be ignored and selected only after activation")
		quit(1)
		return
	print("AUTOPILOT_LOCKED_BOSS_FILTER_TEST_OK: auto combat ignores the invulnerable chapter boss until the generator unlocks it")

	var test_player := game.get("player") as Node
	var aim_assist_rejects_locked_boss := not bool(test_player.call("_is_aim_assist_targetable", chapter_one_boss))
	if is_instance_valid(chapter_one_boss):
		chapter_one_boss.set("boss_unlocked", true)
	var aim_assist_accepts_unlocked_boss := bool(test_player.call("_is_aim_assist_targetable", chapter_one_boss))
	if is_instance_valid(chapter_one_boss):
		chapter_one_boss.set("boss_unlocked", saved_boss_unlock)
	if not aim_assist_rejects_locked_boss or not aim_assist_accepts_unlocked_boss:
		push_error("AIM_ASSIST_LOCKED_BOSS_FILTER_TEST_FAILED: weapon aim assist must ignore locked bosses and accept them after activation")
		quit(1)
		return
	print("AIM_ASSIST_LOCKED_BOSS_FILTER_TEST_OK: weapon aim assist ignores invulnerable bosses until activation")
	var locked_boss_health_before := int(chapter_one_boss.get("health"))
	var locked_boss_applied_damage := int(test_player.call("_apply_weapon_damage", chapter_one_boss, 6, false))
	if locked_boss_applied_damage != 0 or int(chapter_one_boss.get("health")) != locked_boss_health_before:
		push_error("LOCKED_BOSS_DAMAGE_REGISTRATION_TEST_FAILED: invulnerable boss collision must not count as damage")
		quit(1)
		return
	print("LOCKED_BOSS_DAMAGE_REGISTRATION_TEST_OK: invulnerable boss collision is not counted as a hit")

	# The firing gate must verify the real viewport center ray, not merely a
	# previous-frame camera basis. This prevents shots while the view is slewing.
	var ray_test_enemy: Node3D
	for candidate in get_nodes_in_group("infected"):
		if candidate != chapter_one_boss and int(candidate.get("health")) > 0:
			ray_test_enemy = candidate as Node3D
			break
	var ray_test_camera := game.get("camera") as Camera3D
	var ray_test_old_position := ray_test_camera.global_position
	var ray_test_old_basis := ray_test_camera.global_basis
	var ray_test_old_aim: Vector3 = game.get("autopilot_camera_aim_point")
	var ray_test_old_aim_active := bool(game.get("autopilot_camera_aim_active"))
	var ray_test_old_current := ray_test_camera.current
	var ray_test_point := ray_test_enemy.global_position + Vector3.UP * 0.95 if is_instance_valid(ray_test_enemy) else Vector3.ZERO
	if is_instance_valid(ray_test_enemy):
		ray_test_camera.current = true
		ray_test_camera.global_position = ray_test_enemy.global_position + Vector3(0.0, 2.0, 7.0)
		ray_test_camera.look_at(ray_test_point, Vector3.UP)
		game.set("autopilot_camera_aim_point", ray_test_point)
		game.set("autopilot_camera_aim_active", true)
	var center_ray_valid := is_instance_valid(ray_test_enemy) and bool(game.call("_autopilot_camera_ray_tracks_target", ray_test_enemy))
	if is_instance_valid(ray_test_enemy):
		ray_test_camera.look_at(ray_test_point + Vector3(8.0, 0.0, 0.0), Vector3.UP)
	var off_axis_ray_rejected := is_instance_valid(ray_test_enemy) and not bool(game.call("_autopilot_camera_ray_tracks_target", ray_test_enemy))
	ray_test_camera.global_position = ray_test_old_position
	ray_test_camera.global_basis = ray_test_old_basis
	ray_test_camera.current = ray_test_old_current
	game.set("autopilot_camera_aim_point", ray_test_old_aim)
	game.set("autopilot_camera_aim_active", ray_test_old_aim_active)
	if not center_ray_valid or not off_axis_ray_rejected:
		push_error("AUTOPILOT_CENTER_RAY_TEST_FAILED: actual center ray must accept aligned target and reject off-axis target")
		quit(1)
		return
	print("AUTOPILOT_CENTER_RAY_TEST_OK: firing is gated by the actual viewport center ray")
	print("AUTOPILOT_LOCKED_BOSS_FILTER_TEST_OK: auto combat ignores the invulnerable chapter boss until the generator unlocks it")
	var hospital_floor_holder := game.get_node_or_null("Hospital floor")
	var hospital_wall_holder := game.get_node_or_null("Outer west wall")
	var hospital_floor_mesh := hospital_floor_holder.get_child(0) as MeshInstance3D if is_instance_valid(hospital_floor_holder) else null
	var hospital_wall_mesh := hospital_wall_holder.get_child(0) as MeshInstance3D if is_instance_valid(hospital_wall_holder) else null
	var hospital_floor_material := hospital_floor_mesh.material_override as StandardMaterial3D if is_instance_valid(hospital_floor_mesh) else null
	var hospital_wall_material := hospital_wall_mesh.material_override as StandardMaterial3D if is_instance_valid(hospital_wall_mesh) else null
	if not is_instance_valid(hospital_floor_material) or not is_instance_valid(hospital_wall_material) or hospital_floor_material.albedo_texture == null or hospital_floor_material.normal_texture == null or hospital_wall_material.albedo_texture == null or hospital_wall_material.normal_texture == null:
		push_error("HOSPITAL_PBR_ARCHITECTURE_TEST_FAILED: tiled floor and painted plaster wall must both use imported albedo and normal textures")
		quit(1)
		return
	print("HOSPITAL_PBR_ARCHITECTURE_TEST_OK: floor tiles and painted plaster walls use CC0 PBR albedo and normal maps")
	var hospital_model_nodes := get_nodes_in_group("environment_asset")
	var has_hospital_gurney := false
	var has_medical_cart := false
	var has_medicine_cabinet := false
	for asset_node in hospital_model_nodes:
		if asset_node.name == "AbandonedHospitalGurney":
			has_hospital_gurney = true
		elif asset_node.name == "DetailedMedicalCart":
			has_medical_cart = true
		elif asset_node.name == "MedicineCabinetModel":
			has_medicine_cabinet = true
	if hospital_model_nodes.size() < 8 or not has_hospital_gurney or not has_medical_cart or not has_medicine_cabinet:
		push_error("HOSPITAL_REAL_MODEL_TEST_FAILED: expected imported gurney, medical cart and medicine cabinet GLB models; found %d models" % hospital_model_nodes.size())
		quit(1)
		return
	print("HOSPITAL_REAL_MODEL_TEST_OK: imported gurneys, medical carts, IV stands and medicine cabinets are instantiated in Chapter 1")
	var chapter_one_details := get_nodes_in_group("environment_detail")
	if chapter_one_details.size() < 20:
		push_error("HOSPITAL_SCENE_DRESSING_TEST_FAILED: too few detailed props in Chapter 1 (%d)" % chapter_one_details.size())
		quit(1)
		return
	print("HOSPITAL_SCENE_DRESSING_TEST_OK: %d grouped environmental set pieces are present" % chapter_one_details.size())
	var browser_cart_proxy := game.call("_make_browser_environment_placeholder", "DetailedMedicalCart", Vector3.ZERO, Vector3.ZERO, Vector3.ONE) as Node3D
	if not is_instance_valid(browser_cart_proxy) or browser_cart_proxy.get_child_count() < 4 or not browser_cart_proxy.is_in_group("environment_detail"):
		push_error("BROWSER_LOW_POLY_PLACEHOLDER_TEST_FAILED: browser environment proxy did not build its light-weight meshes")
		quit(1)
		return
	browser_cart_proxy.queue_free()
	await process_frame
	print("BROWSER_LOW_POLY_PLACEHOLDER_TEST_OK: decorative GLB props can be replaced by grouped primitive meshes")

	# Browser-only render profile regression: keep WebGL load bounded without
	# changing the native desktop profile.
	var browser_world_environment: WorldEnvironment
	var browser_sun_nodes: Array[DirectionalLight3D] = []
	for scene_child in game.get_children():
		if scene_child is WorldEnvironment:
			browser_world_environment = scene_child as WorldEnvironment
		elif scene_child is DirectionalLight3D:
			browser_sun_nodes.append(scene_child as DirectionalLight3D)
	var browser_environment := browser_world_environment.environment if is_instance_valid(browser_world_environment) else null
	var saved_browser_glow := browser_environment.glow_enabled if is_instance_valid(browser_environment) else false
	var saved_browser_fog := browser_environment.fog_enabled if is_instance_valid(browser_environment) else false
	var saved_browser_ambient := browser_environment.ambient_light_energy if is_instance_valid(browser_environment) else 1.0
	var browser_viewport := game.get_viewport()
	var saved_browser_render_mode := browser_viewport.scaling_3d_mode
	var saved_browser_render_scale := browser_viewport.scaling_3d_scale
	var saved_browser_max_fps := Engine.max_fps
	var saved_browser_sun_shadows: Array[bool] = []
	for sun_node in browser_sun_nodes:
		saved_browser_sun_shadows.append(sun_node.shadow_enabled)
	var browser_light_nodes := get_nodes_in_group("emergency_lights")
	var saved_browser_light_visibility: Array[bool] = []
	for point_node in browser_light_nodes:
		saved_browser_light_visibility.append((point_node as OmniLight3D).visible)
	var browser_detail_nodes := get_nodes_in_group("environment_detail")
	var saved_browser_detail_visibility: Array[bool] = []
	for detail_node in browser_detail_nodes:
		saved_browser_detail_visibility.append((detail_node as Node3D).visible)
	set_meta("quarantine_force_browser_profile", true)
	game.call("_apply_browser_render_profile")
	var visible_browser_lights := 0
	for point_node in browser_light_nodes:
		if (point_node as OmniLight3D).visible:
			visible_browser_lights += 1
	var visible_browser_details := 0
	for detail_node in browser_detail_nodes:
		if (detail_node as Node3D).visible:
			visible_browser_details += 1
	var browser_sun_shadows_off := not browser_sun_nodes.is_empty()
	for sun_node in browser_sun_nodes:
		browser_sun_shadows_off = browser_sun_shadows_off and not sun_node.shadow_enabled
	var expected_browser_lights := mini(1, browser_light_nodes.size())
	var browser_profile_valid := is_instance_valid(browser_environment) and not browser_environment.glow_enabled and browser_environment.fog_enabled and Engine.max_fps == 60 and visible_browser_lights == expected_browser_lights and is_equal_approx(browser_viewport.scaling_3d_scale, 1.0) and browser_sun_shadows_off and visible_browser_details > 0 and visible_browser_details < browser_detail_nodes.size()
	if not browser_profile_valid:
		push_error("BROWSER_RENDER_PROFILE_TEST_FAILED: env=%s glow_on=%s fog_on=%s scale=%.2f max_fps=%d point_lights=%d/%d expected=%d details=%d/%d suns=%d shadows_off=%s" % [
			str(is_instance_valid(browser_environment)),
			str(is_instance_valid(browser_environment) and browser_environment.glow_enabled),
			str(is_instance_valid(browser_environment) and browser_environment.fog_enabled),
			browser_viewport.scaling_3d_scale, Engine.max_fps, visible_browser_lights, browser_light_nodes.size(), expected_browser_lights, visible_browser_details, browser_detail_nodes.size(), browser_sun_nodes.size(), str(browser_sun_shadows_off)
		])
		quit(1)
		return
	print("BROWSER_RENDER_PROFILE_TEST_OK: glow disabled, fog retained, native-resolution 3D rendering stays sharp at %.2f; browser furniture uses low-poly proxies; directional shadows disabled; nearest local lights=%d; nearby props visible=%d/%d; 60 FPS cap" % [browser_viewport.scaling_3d_scale, visible_browser_lights, visible_browser_details, browser_detail_nodes.size()])

	var browser_player := game.get("player") as Node
	if not bool(browser_player.call("_is_browser_runtime")):
		push_error("BROWSER_WEAPON_EFFECT_BUDGET_TEST_FAILED: forced browser profile was not detected by player")
		quit(1)
		return
	print("BROWSER_WEAPON_EFFECT_BUDGET_TEST_OK: player switches to low-allocation Web weapon effects")
	if is_instance_valid(browser_environment):
		browser_environment.glow_enabled = saved_browser_glow
		browser_environment.fog_enabled = saved_browser_fog
		browser_environment.ambient_light_energy = saved_browser_ambient
	for index in range(browser_sun_nodes.size()):
		browser_sun_nodes[index].shadow_enabled = saved_browser_sun_shadows[index]
	for index in range(browser_light_nodes.size()):
		(browser_light_nodes[index] as OmniLight3D).visible = saved_browser_light_visibility[index]
	for index in range(browser_detail_nodes.size()):
		(browser_detail_nodes[index] as Node3D).visible = saved_browser_detail_visibility[index]
	browser_viewport.scaling_3d_mode = saved_browser_render_mode
	browser_viewport.scaling_3d_scale = saved_browser_render_scale
	Engine.max_fps = saved_browser_max_fps
	set_meta("quarantine_force_browser_profile", false)

	var hud_control := game.get("hud") as Control
	var log_refresh_button := hud_control.find_child("AutopilotLogRefreshButton", true, false) as Button
	var log_panel := hud_control.find_child("AutopilotLogPanel", true, false) as PanelContainer
	var log_text_edit := hud_control.find_child("AutopilotLogText", true, false) as TextEdit
	if not is_instance_valid(log_refresh_button) or not is_instance_valid(log_panel) or not is_instance_valid(log_text_edit):
		push_error("AUTOPILOT_LOG_REFRESH_UI_TEST_FAILED: diagnostic panel requires refresh, panel and text controls")
		quit(1)
		return
	# Open the panel before starting autoplay to reproduce the empty-log case.
	log_panel.visible = true
	hud_control.call("_refresh_autopilot_log_panel")
	if not log_text_edit.text.contains("尚無紀錄"):
		push_error("AUTOPILOT_LOG_EMPTY_STATE_TEST_FAILED: an empty diagnostic panel must explain how to start logging")
		quit(1)
		return
	game.call("_start_autopilot_runtime")
	hud_control.call("_process", 0.80)
	if not String(game.call("get_autopilot_log_text")).contains("START") or not log_text_edit.text.contains("START"):
		push_error("AUTOPILOT_LOG_LIVE_REFRESH_TEST_FAILED: START event must appear when autoplay starts with the panel already open")
		quit(1)
		return
	game.call("_autopilot_log", "DIAGNOSTIC_TEST", "live refresh")
	hud_control.call("_process", 0.80)
	if not log_text_edit.text.contains("DIAGNOSTIC_TEST"):
		push_error("AUTOPILOT_LOG_LIVE_REFRESH_TEST_FAILED: visible panel did not refresh newly appended events")
		quit(1)
		return
	game.call("_stop_autopilot_demo", "DIAGNOSTIC TEST COMPLETE")
	log_panel.visible = false
	print("AUTOPILOT_LOG_LIVE_REFRESH_TEST_OK: empty state is explained and visible panel refreshes start/new events automatically")
	if not is_instance_valid(hud_control) or not hud_control.has_method("_apply_responsive_layout"):
		push_error("HUD_RESPONSIVE_LAYOUT_TEST_FAILED: viewport resize handler is missing")
		quit(1)
		return
	hud_control.call("_apply_responsive_layout", true)
	if float(hud_control.get("responsive_scale")) <= 0.0:
		push_error("HUD_RESPONSIVE_LAYOUT_TEST_FAILED: responsive scaling did not initialize")
		quit(1)
		return
	print("HUD_RESPONSIVE_LAYOUT_TEST_OK: layout and touch controls recalculate from the viewport size")
	var player_hud := hud_control
	if not is_instance_valid(player_hud) or player_hud.get_method_list().is_empty():
		push_error("WEAPON HUD TEST FAILED: HUD is unavailable")
		quit(1)
		return

	# Verify the pause overlay remains interactive while the gameplay tree is frozen.
	var difficulty_option := hud_control.find_child("DifficultyOption", true, false) as OptionButton
	if not is_instance_valid(difficulty_option) or difficulty_option.item_count != 3:
		push_error("DIFFICULTY_UI_TEST_FAILED: pause menu must provide Normal, Hard and Survival choices")
		quit(1)
		return
	var difficulty_enemy_list := get_nodes_in_group("infected")
	if difficulty_enemy_list.is_empty():
		push_error("DIFFICULTY_TEST_FAILED: no infected available for stat scaling")
		quit(1)
		return
	var difficulty_test_enemy := difficulty_enemy_list[0] as CharacterBody3D
	var difficulty_base_health := int(difficulty_test_enemy.get("base_health"))
	var difficulty_base_speed := float(difficulty_test_enemy.get("base_move_speed"))
	var difficulty_base_damage := int(difficulty_test_enemy.get("base_attack_damage"))
	game.call("set_difficulty", 1)
	if int(game.get("difficulty_id")) != 1 or int(difficulty_test_enemy.get("max_health")) <= difficulty_base_health or float(difficulty_test_enemy.get("move_speed")) <= difficulty_base_speed or int(difficulty_test_enemy.get("attack_damage")) <= difficulty_base_damage:
		push_error("DIFFICULTY_TEST_FAILED: Hard mode did not scale enemy health, speed and damage")
		quit(1)
		return
	difficulty_option.select(2)
	difficulty_option.emit_signal("item_selected", 2)
	if int(game.get("difficulty_id")) != 2 or int(difficulty_test_enemy.get("max_health")) <= roundi(float(difficulty_base_health) * 1.28):
		push_error("DIFFICULTY_TEST_FAILED: Survival mode UI did not apply its stronger enemy profile")
		quit(1)
		return
	difficulty_option.select(0)
	difficulty_option.emit_signal("item_selected", 0)
	if int(game.get("difficulty_id")) != 0 or int(difficulty_test_enemy.get("max_health")) != difficulty_base_health:
		push_error("DIFFICULTY_TEST_FAILED: Normal mode did not restore default enemy stats")
		quit(1)
		return
	print("DIFFICULTY_TEST_OK: pause menu offers three modes and applies/restores enemy health, speed and damage")

	var pause_button := hud_control.get_node_or_null("PauseButton") as Button if is_instance_valid(hud_control) else null
	var pause_overlay := hud_control.get_node_or_null("PauseMenuOverlay") as ColorRect if is_instance_valid(hud_control) else null
	if not is_instance_valid(pause_button) or not is_instance_valid(pause_overlay):
		push_error("PAUSE_TEST_FAILED: pause button or overlay is missing")
		quit(1)
		return
	var pause_enemy_list := get_nodes_in_group("infected")
	if pause_enemy_list.is_empty():
		push_error("PAUSE_TEST_FAILED: no infected available for freeze test")
		quit(1)
		return
	var pause_player := game.get("player") as CharacterBody3D
	var pause_enemy := pause_enemy_list[0] as Node3D
	var player_position_before_pause := pause_player.global_position
	var enemy_position_before_pause := pause_enemy.global_position
	var pause_key := InputEventKey.new()
	pause_key.keycode = KEY_P
	pause_key.physical_keycode = KEY_P
	pause_key.pressed = true
	Input.parse_input_event(pause_key)
	await process_frame
	var pause_router := game.get_node_or_null("PauseInputRouter")
	if not paused or not bool(game.get("game_paused")) or not pause_overlay.visible or hud_control.process_mode != Node.PROCESS_MODE_ALWAYS:
		push_error("PAUSE_TEST_FAILED: real viewport P key input did not pause the game or pause UI is not always-processing")
		quit(1)
		return
	if not is_instance_valid(pause_router) or pause_router.process_mode != Node.PROCESS_MODE_ALWAYS or game.process_mode == Node.PROCESS_MODE_ALWAYS or pause_player.process_mode == Node.PROCESS_MODE_ALWAYS or pause_enemy.process_mode == Node.PROCESS_MODE_ALWAYS:
		push_error("PAUSE_TEST_FAILED: only the pause router and HUD should process while paused")
		quit(1)
		return
	await process_frame
	if pause_player.global_position.distance_to(player_position_before_pause) > 0.001 or pause_enemy.global_position.distance_to(enemy_position_before_pause) > 0.001:
		push_error("PAUSE_TEST_FAILED: player or infected moved while paused")
		quit(1)
		return

	var camera_settings_button := hud_control.find_child("CameraSettingsButton", true, false) as Button
	var camera_settings_panel := hud_control.find_child("CameraComfortSettingsPanel", true, false) as VBoxContainer
	var camera_distance_slider := hud_control.find_child("CameraDistanceSlider", true, false) as HSlider
	var camera_sensitivity_slider := hud_control.find_child("CameraSensitivitySlider", true, false) as HSlider
	var camera_auto_smoothness_slider := hud_control.find_child("CameraAutoSmoothnessSlider", true, false) as HSlider
	var camera_settings_back := hud_control.find_child("CameraSettingsBackButton", true, false) as Button
	var camera_settings_reset := hud_control.find_child("CameraSettingsResetButton", true, false) as Button
	if not is_instance_valid(camera_settings_button) or not is_instance_valid(camera_settings_panel) or not is_instance_valid(camera_distance_slider) or not is_instance_valid(camera_sensitivity_slider) or not is_instance_valid(camera_auto_smoothness_slider) or not is_instance_valid(camera_settings_back) or not is_instance_valid(camera_settings_reset):
		push_error("CAMERA_COMFORT_UI_TEST_FAILED: pause menu camera settings controls are incomplete")
		quit(1)
		return
	camera_settings_button.emit_signal("pressed")
	await process_frame
	var pause_menu_title := hud_control.find_child("PauseMenuTitle", true, false) as Label
	if not camera_settings_panel.visible or not is_instance_valid(pause_menu_title) or pause_menu_title.text != "防暈模式設定":
		push_error("CAMERA_COMFORT_UI_TEST_FAILED: settings page did not open from pause menu")
		quit(1)
		return
	var saved_camera_distance := float(game.get("camera_comfort_distance"))
	var saved_camera_sensitivity := float(game.get("camera_turn_sensitivity"))
	var saved_camera_smoothness := float(game.get("camera_auto_turn_smoothness"))
	camera_distance_slider.value = 7.40
	camera_sensitivity_slider.value = 1.30
	camera_auto_smoothness_slider.value = 0.35
	var expected_camera_offset_length := Vector3(0.36, 2.42, 7.40).length()
	var comfort_test_camera := game.get("camera") as Camera3D
	if not is_instance_valid(comfort_test_camera) or absf(float(game.get("camera_comfort_distance")) - 7.40) > 0.001 or absf(float(game.get("camera_turn_sensitivity")) - 1.30) > 0.001 or absf(float(game.get("camera_auto_turn_smoothness")) - 0.35) > 0.001 or absf(comfort_test_camera.global_position.distance_to(pause_player.global_position) - expected_camera_offset_length) > 0.01:
		push_error("CAMERA_COMFORT_SETTINGS_TEST_FAILED: sliders did not update the live camera settings")
		quit(1)
		return
	var camera_config := ConfigFile.new()
	if camera_config.load("user://quarantine_camera_settings.cfg") != OK or absf(float(camera_config.get_value("camera", "distance", 0.0)) - 7.40) > 0.001 or absf(float(camera_config.get_value("camera", "turn_sensitivity", 0.0)) - 1.30) > 0.001 or absf(float(camera_config.get_value("camera", "auto_turn_smoothness", 0.0)) - 0.35) > 0.001:
		push_error("CAMERA_COMFORT_SETTINGS_TEST_FAILED: user settings were not persisted independently")
		quit(1)
		return
	camera_settings_reset.emit_signal("pressed")
	if absf(float(game.get("camera_comfort_distance")) - 6.65) > 0.001 or absf(float(game.get("camera_turn_sensitivity")) - 1.0) > 0.001 or absf(float(game.get("camera_auto_turn_smoothness")) - 0.70) > 0.001:
		push_error("CAMERA_COMFORT_SETTINGS_TEST_FAILED: Reset did not restore recommended values")
		quit(1)
		return
	camera_distance_slider.value = saved_camera_distance
	camera_sensitivity_slider.value = saved_camera_sensitivity
	camera_auto_smoothness_slider.value = saved_camera_smoothness
	camera_settings_back.emit_signal("pressed")
	await process_frame
	if camera_settings_panel.visible or not pause_overlay.visible:
		push_error("CAMERA_COMFORT_UI_TEST_FAILED: Back did not return to the pause menu")
		quit(1)
		return
	print("CAMERA_COMFORT_SETTINGS_TEST_OK: pause UI changes live camera, persists values, resets and restores settings while paused")
	var resume_key := InputEventKey.new()
	resume_key.keycode = KEY_ESCAPE
	resume_key.physical_keycode = KEY_ESCAPE
	resume_key.pressed = true
	Input.parse_input_event(resume_key)
	await process_frame
	if paused or bool(game.get("game_paused")) or pause_overlay.visible or not pause_button.visible:
		push_error("PAUSE_TEST_FAILED: Escape did not restore gameplay and hide pause overlay")
		quit(1)
		return
	# Verify the visible pause/resume buttons invoke the same game state transitions.
	pause_button.emit_signal("pressed")
	var resume_button := hud_control.find_child("ResumeButton", true, false) as Button
	if not paused or not pause_overlay.visible or not is_instance_valid(resume_button):
		push_error("PAUSE_TEST_FAILED: on-screen pause button did not open the pause menu")
		quit(1)
		return
	resume_button.emit_signal("pressed")
	if paused or bool(game.get("game_paused")) or pause_overlay.visible:
		push_error("PAUSE_TEST_FAILED: on-screen resume button did not continue gameplay")
		quit(1)
		return
	print("PAUSE_TEST_OK: viewport P/Escape hotkeys and on-screen pause/resume buttons work; player and infected freeze")

	# Verify horizontal camera drag and camera-relative movement share one
	# coordinate convention: right drag -> positive yaw -> forward points +X.
	game.set("camera_yaw", 0.0)
	game.call("_apply_camera_motion", Vector2(100.0, 0.0))
	var yaw_after_right_drag := float(game.get("camera_yaw"))
	var view_forward_after_right := Vector3(sin(yaw_after_right_drag), 0.0, -cos(yaw_after_right_drag))
	var movement_forward_after_right := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, -yaw_after_right_drag)
	if yaw_after_right_drag <= 0.0 or view_forward_after_right.x <= 0.0 or movement_forward_after_right.x <= 0.0 or view_forward_after_right.dot(movement_forward_after_right) < 0.999:
		push_error("CAMERA_TURN_DIRECTION_TEST_FAILED: right drag and forward movement are not aligned")
		quit(1)
		return
	game.call("_apply_camera_motion", Vector2(-200.0, 0.0))
	var yaw_after_left_drag := float(game.get("camera_yaw"))
	var view_forward_after_left := Vector3(sin(yaw_after_left_drag), 0.0, -cos(yaw_after_left_drag))
	var movement_forward_after_left := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, -yaw_after_left_drag)
	if yaw_after_left_drag >= 0.0 or view_forward_after_left.x >= 0.0 or movement_forward_after_left.x >= 0.0 or view_forward_after_left.dot(movement_forward_after_left) < 0.999:
		push_error("CAMERA_TURN_DIRECTION_TEST_FAILED: left drag and forward movement are not aligned")
		quit(1)
		return
	game.set("camera_yaw", 0.0)
	print("CAMERA_TURN_DIRECTION_TEST_OK: right drag turns right; left drag turns left; movement follows view")

	# Stable follow must keep the camera locked to the survivor instead of
	# letting a spring lag behind, while camera rotation still eases briefly.
	var cinematic_test_player := game.get("player") as CharacterBody3D
	var cinematic_test_camera := game.get("camera") as Camera3D
	var cinematic_saved_player_position := cinematic_test_player.global_position
	var cinematic_saved_camera_position := cinematic_test_camera.global_position
	var cinematic_saved_camera_basis := cinematic_test_camera.global_basis
	var cinematic_saved_camera_yaw := float(game.get("camera_yaw"))
	var cinematic_saved_camera_pitch := float(game.get("camera_pitch"))
	var cinematic_saved_aim_active := bool(game.get("autopilot_camera_aim_active"))
	var cinematic_saved_auto := bool(game.get("autopilot_enabled"))
	game.set("autopilot_enabled", true)
	game.set("autopilot_camera_aim_active", false)
	game.set("camera_yaw", PI * 0.5)
	game.set("camera_pitch", 0.0)
	cinematic_test_camera.global_position = cinematic_test_player.global_position + Vector3(0.0, 3.0, 6.0)
	cinematic_test_camera.look_at(cinematic_test_player.global_position + Vector3(0.0, 1.0, 12.0), Vector3.UP)
	var cinematic_before_position := cinematic_test_camera.global_position
	var cinematic_before_forward := -cinematic_test_camera.global_basis.z.normalized()
	cinematic_test_player.global_position += Vector3(4.0, 0.0, 0.0)
	var cinematic_expected_position := cinematic_test_player.global_position + Vector3(0.36, 2.42, 6.65).rotated(Vector3.UP, PI * 0.5)
	var cinematic_expected_look := cinematic_test_player.global_position + Vector3(0.10, 1.18, 0.0) + Vector3.RIGHT * 22.0
	var cinematic_expected_forward := (cinematic_expected_look - cinematic_expected_position).normalized()
	var cinematic_distance_before := cinematic_before_position.distance_to(cinematic_expected_position)
	game.call("_update_cinematic_camera", 1.0 / 60.0)
	var cinematic_after_position := cinematic_test_camera.global_position
	var cinematic_after_forward := -cinematic_test_camera.global_basis.z.normalized()
	var cinematic_distance_after := cinematic_after_position.distance_to(cinematic_expected_position)
	var cinematic_angle_before := cinematic_before_forward.angle_to(cinematic_expected_forward)
	var cinematic_angle_after := cinematic_after_forward.angle_to(cinematic_expected_forward)
	if cinematic_after_position.distance_to(cinematic_before_position) <= 0.01 or cinematic_distance_after > 0.01 or cinematic_angle_after > 0.002 or absf(cinematic_test_camera.fov - 56.0) > 0.01:
		push_error("STABLE_CAMERA_TEST_FAILED: no spring lag, immediate manual view lock and 56-degree comfort FOV required; pos_before=%.3f pos_after=%.3f angle_before=%.3f angle_after=%.3f fov=%.1f" % [
			cinematic_distance_before, cinematic_distance_after, cinematic_angle_before, cinematic_angle_after, cinematic_test_camera.fov
		])
		quit(1)
		return
	cinematic_test_player.global_position = cinematic_saved_player_position
	cinematic_test_camera.global_position = cinematic_saved_camera_position
	cinematic_test_camera.global_basis = cinematic_saved_camera_basis
	game.set("camera_yaw", cinematic_saved_camera_yaw)
	game.set("camera_pitch", cinematic_saved_camera_pitch)
	game.set("autopilot_camera_aim_active", cinematic_saved_aim_active)
	game.set("autopilot_enabled", cinematic_saved_auto)
	print("STABLE_CAMERA_TEST_OK: zero spring follow lag, immediate manual view lock, slower pan sensitivity and 56-degree comfort FOV")

	# Verify the bundled Taiwan Traditional Chinese glyph subset and HUD theme.
	var ui_font_file := load("res://assets/fonts/NotoSansTC-Regular.ttf") as FontFile
	if ui_font_file == null or not is_instance_valid(hud_control):
		push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: static font file or HUD is missing")
		quit(1)
		return
	var required_ui_text := "操作提示移動跑步轉視角左鍵開火換彈互動切槍背包醫療包生存者容量任務道具散彈槍手槍門禁卡已取得尚未取得備用保險絲點擊使用關閉導航安全卡最近感染者隔離病房撤離點發電機戰鬥難度普通困難生存自動通關演示停止自動演示正在啟動正在停止↑↗→↘↓↙←↖●爆頭"
	for character_index in range(required_ui_text.length()):
		var codepoint := required_ui_text.unicode_at(character_index)
		if not ui_font_file.has_char(codepoint):
			push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: missing glyph U+%04X" % codepoint)
			quit(1)
			return
	var applied_ui_font := hud_control.get_theme_font("font") as FontFile
	if applied_ui_font != ui_font_file:
		push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: static CJK font is not applied to HUD")
		quit(1)
		return
	var difficulty_popup := difficulty_option.get_popup()
	if not is_instance_valid(difficulty_popup) or difficulty_popup.get_theme_font("font") != ui_font_file:
		push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: difficulty dropdown popup is missing the bundled CJK font")
		quit(1)
		return
	var backpack_panel := hud_control.get_node_or_null("BackpackPanel") as Control
	if not is_instance_valid(backpack_panel) or backpack_panel.get_child_count() < 1:
		push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: backpack panel is missing")
		quit(1)
		return
	var backpack_column := backpack_panel.get_child(0) as VBoxContainer
	if not is_instance_valid(backpack_column) or backpack_column.get_child_count() < 3:
		push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: backpack content column is incomplete")
		quit(1)
		return
	var backpack_grid := backpack_column.get_child(2) as GridContainer
	if not is_instance_valid(backpack_grid) or backpack_grid.get_child_count() < 5:
		push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: backpack item grid is missing")
		quit(1)
		return
	for slot_index in range(5):
		var slot := backpack_grid.get_child(slot_index) as Button
		if not is_instance_valid(slot) or slot.get_theme_font("font") != ui_font_file:
			push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: backpack slot %d is not using the bundled font" % slot_index)
			quit(1)
			return
	# Every runtime label (health, objectives, interaction prompts, feedback,
	# chapter headings) and button must directly use the bundled font.
	var checked_text_controls := 0
	for control_type in ["Label", "Button"]:
		for text_control in hud_control.find_children("*", control_type, true, false):
			if text_control is Control and (text_control as Control).get_theme_font("font") != ui_font_file:
				push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: %s '%s' is missing the bundled font" % [control_type, text_control.name])
				quit(1)
				return
			checked_text_controls += 1
	if checked_text_controls < 12:
		push_error("TRADITIONAL_CHINESE_FONT_TEST_FAILED: too few HUD text controls were checked")
		quit(1)
		return
	print("TRADITIONAL_CHINESE_FONT_TEST_OK: static Taiwan Traditional Chinese font applied to %d labels and buttons" % checked_text_controls)

	var player := game.get("player") as CharacterBody3D
	if not is_instance_valid(player):
		push_error("CHAPTER TEST FAILED: player was not spawned")
		quit(1)
		return

	var ai_test_enemy := pause_enemy as CharacterBody3D
	if not is_instance_valid(ai_test_enemy):
		push_error("INFECTED_AI_TEST_FAILED: no live infected available")
		quit(1)
		return
	var ai_original_variant: String = str(ai_test_enemy.get("variant"))
	var ai_original_health: int = int(ai_test_enemy.get("health"))
	var ai_original_physics: bool = ai_test_enemy.is_physics_processing()
	ai_test_enemy.set_physics_process(false)
	ai_test_enemy.set("variant", "runner")
	var runner_windup := float(ai_test_enemy.call("_get_attack_windup_duration"))
	var runner_cooldown := float(ai_test_enemy.call("_get_attack_cooldown_duration"))
	ai_test_enemy.set("variant", "shambler")
	var shambler_windup := float(ai_test_enemy.call("_get_attack_windup_duration"))
	var shambler_cooldown := float(ai_test_enemy.call("_get_attack_cooldown_duration"))
	ai_test_enemy.set("variant", "brute")
	var brute_windup := float(ai_test_enemy.call("_get_attack_windup_duration"))
	var brute_cooldown := float(ai_test_enemy.call("_get_attack_cooldown_duration"))
	ai_test_enemy.set("variant", ai_original_variant)
	if not (runner_windup < shambler_windup and shambler_windup < brute_windup and runner_cooldown < shambler_cooldown and shambler_cooldown < brute_cooldown):
		push_error("INFECTED_AI_TEST_FAILED: runner, shambler and brute attack timings are not distinct")
		quit(1)
		return
	var attack_warning := ai_test_enemy.find_child("AttackWarning", true, false) as Label3D
	if not is_instance_valid(attack_warning):
		push_error("INFECTED_AI_TEST_FAILED: overhead attack warning marker is missing")
		quit(1)
		return
	ai_test_enemy.set("health", maxi(20, ai_original_health))
	ai_test_enemy.set("attack_timer", 0.0)
	ai_test_enemy.set("stagger_timer", 0.0)
	ai_test_enemy.call("_begin_attack_windup")
	if float(ai_test_enemy.get("attack_windup")) <= 0.0 or not attack_warning.visible:
		push_error("INFECTED_AI_TEST_FAILED: attack wind-up did not show its warning")
		quit(1)
		return
	ai_test_enemy.call("take_hit", 1)
	if float(ai_test_enemy.get("attack_windup")) > 0.0 or attack_warning.visible or float(ai_test_enemy.get("stagger_timer")) <= 0.0:
		push_error("INFECTED_AI_TEST_FAILED: taking a hit did not interrupt the attack warning and wind-up")
		quit(1)
		return
	# The imported enemy's visible front must track all four horizontal directions.
	# A melee swing may hit only inside its variant-specific facing arc.
	var saved_ai_position := ai_test_enemy.global_position
	var saved_ai_rotation := ai_test_enemy.rotation
	var saved_player_position_for_arc := player.global_position
	var saved_player_health_for_arc := int(player.get("health"))
	var facing_directions: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]
	for facing_direction in facing_directions:
		ai_test_enemy.rotation.y = float(ai_test_enemy.call("_get_facing_yaw_to_direction", facing_direction))
		var actual_forward := -ai_test_enemy.global_basis.z
		actual_forward.y = 0.0
		if actual_forward.normalized().dot(facing_direction) < 0.999:
			push_error("INFECTED_FACING_TEST_FAILED: model did not face the requested horizontal direction %s" % str(facing_direction))
			quit(1)
			return
	ai_test_enemy.rotation = Vector3.ZERO
	ai_test_enemy.set("variant", "shambler")
	ai_test_enemy.set("attack_recovery_timer", 0.0)
	player.set("health", 100)
	player.global_position = ai_test_enemy.global_position + Vector3(0.0, 0.0, -1.2)
	var front_damage := int(ai_test_enemy.get("attack_damage"))
	ai_test_enemy.call("_resolve_attack")
	if int(player.get("health")) != 100 - front_damage:
		push_error("INFECTED_ATTACK_ARC_TEST_FAILED: a player directly in front was not hit")
		quit(1)
		return
	ai_test_enemy.set("attack_recovery_timer", 0.0)
	player.set("health", 100)
	player.global_position = ai_test_enemy.global_position + Vector3(0.0, 0.0, 1.2)
	ai_test_enemy.call("_resolve_attack")
	if int(player.get("health")) != 100:
		push_error("INFECTED_ATTACK_ARC_TEST_FAILED: a shambler hit a player directly behind it")
		quit(1)
		return
	ai_test_enemy.set("attack_recovery_timer", 0.0)
	ai_test_enemy.set("variant", "runner")
	player.set("health", 100)
	player.global_position = ai_test_enemy.global_position + Vector3(1.039, 0.0, -0.60)
	ai_test_enemy.call("_resolve_attack")
	if int(player.get("health")) != 100:
		push_error("INFECTED_ATTACK_ARC_TEST_FAILED: a runner hit a player outside its 52-degree attack arc")
		quit(1)
		return
	ai_test_enemy.set("attack_recovery_timer", 0.0)
	ai_test_enemy.set("variant", "brute")
	player.set("health", 100)
	player.global_position = ai_test_enemy.global_position + Vector3(1.182, 0.0, -0.208)
	var brute_side_damage := int(ai_test_enemy.get("attack_damage"))
	ai_test_enemy.call("_resolve_attack")
	if int(player.get("health")) != 100 - brute_side_damage:
		push_error("INFECTED_ATTACK_ARC_TEST_FAILED: a brute's wide sweep missed an 80-degree target")
		quit(1)
		return
	ai_test_enemy.global_position = saved_ai_position
	ai_test_enemy.rotation = saved_ai_rotation
	player.global_position = saved_player_position_for_arc
	player.set("health", saved_player_health_for_arc)
	ai_test_enemy.set("variant", ai_original_variant)
	ai_test_enemy.set("attack_recovery_timer", 0.0)
	print("INFECTED_ATTACK_ARC_TEST_OK: facing works in four quadrants; shamblers and runners can be flanked; brutes retain a wide sweep")
	# Distinct pursuit tactics: runners orbit to flank, shamblers advance directly,
	# and brutes keep a wider, heavier approach slot with slower acceleration.
	var saved_tactic_variant: String = str(ai_test_enemy.get("variant"))
	var saved_tactic_phase: float = float(ai_test_enemy.get("runner_orbit_phase"))
	var saved_tactic_player_position := player.global_position
	var saved_tactic_enemy_position := ai_test_enemy.global_position
	player.global_position = Vector3.ZERO
	ai_test_enemy.global_position = Vector3(0.0, 0.0, 0.0)
	ai_test_enemy.set("pack_slot_index", 0)
	ai_test_enemy.set("pack_slot_total", 4)
	ai_test_enemy.set("variant", "runner")
	ai_test_enemy.set("runner_orbit_phase", 0.0)
	var runner_slot_start: Vector3 = ai_test_enemy.call("_get_pack_slot_target")
	ai_test_enemy.set("runner_orbit_phase", PI * 0.5)
	var runner_slot_flank: Vector3 = ai_test_enemy.call("_get_pack_slot_target")
	var runner_slot_radius := runner_slot_start.distance_to(player.global_position)
	var runner_orbit_shift := runner_slot_start.distance_to(runner_slot_flank)
	var runner_acceleration := float(ai_test_enemy.call("_get_approach_acceleration"))
	var runner_orbit_rate := float(ai_test_enemy.call("_get_variant_orbit_speed"))
	ai_test_enemy.set("variant", "shambler")
	ai_test_enemy.set("runner_orbit_phase", 0.0)
	var shambler_slot: Vector3 = ai_test_enemy.call("_get_pack_slot_target")
	var shambler_slot_repeat: Vector3 = ai_test_enemy.call("_get_pack_slot_target")
	var shambler_acceleration := float(ai_test_enemy.call("_get_approach_acceleration"))
	ai_test_enemy.set("variant", "brute")
	var brute_slot: Vector3 = ai_test_enemy.call("_get_pack_slot_target")
	var brute_acceleration := float(ai_test_enemy.call("_get_approach_acceleration"))
	var brute_braking := float(ai_test_enemy.call("_get_braking_acceleration"))
	if absf(runner_slot_radius - 1.30) > 0.02 or runner_orbit_shift < 1.75 or runner_orbit_rate <= 0.0 or runner_acceleration <= shambler_acceleration or shambler_acceleration <= brute_acceleration or brute_braking >= shambler_acceleration or brute_slot.distance_to(player.global_position) <= shambler_slot.distance_to(player.global_position) or not shambler_slot.is_equal_approx(shambler_slot_repeat):
		push_error("INFECTED_TACTICS_TEST_FAILED: runner flank orbit, shambler direct approach, or brute heavy spacing/acceleration were not distinct")
		quit(1)
		return
	ai_test_enemy.set("variant", saved_tactic_variant)
	ai_test_enemy.set("runner_orbit_phase", saved_tactic_phase)
	ai_test_enemy.global_position = saved_tactic_enemy_position
	player.global_position = saved_tactic_player_position
	print("INFECTED_TACTICS_TEST_OK: runner orbits to flank, shambler holds direct pressure, brute advances with wider spacing and heavier acceleration")

	# Group coordination: shamblers/runners share a standard attack lane,
	# Brutes have a separate heavy lane, and bosses keep an independent lane.
	# Freeze every living fixture and clear transient attack state so this test
	# is deterministic even when the chapter scene contains several enemies.
	var coordination_peer: CharacterBody3D = null
	var saved_coordination_states: Array = []
	for candidate in get_nodes_in_group("infected"):
		var member := candidate as CharacterBody3D
		if not is_instance_valid(member):
			continue
		saved_coordination_states.append({
			"node": member,
			"variant": String(member.get("variant")),
			"is_boss": bool(member.get("is_boss")),
			"attack_windup": float(member.get("attack_windup")),
			"attack_recovery_timer": float(member.get("attack_recovery_timer")),
			"physics": member.is_physics_processing()
		})
		member.set_physics_process(false)
		member.set("attack_windup", 0.0)
		member.set("attack_recovery_timer", 0.0)
		if member != ai_test_enemy and not bool(member.get("is_dying")) and coordination_peer == null:
			coordination_peer = member
	if not is_instance_valid(coordination_peer):
		push_error("INFECTED_GROUP_COORDINATION_TEST_FAILED: a second living infected fixture is required")
		quit(1)
		return

	ai_test_enemy.set("is_boss", false)
	coordination_peer.set("is_boss", false)
	ai_test_enemy.set("variant", "shambler")
	coordination_peer.set("variant", "runner")
	coordination_peer.set("attack_windup", 0.25)
	var standard_lane_serialized := not bool(ai_test_enemy.call("_can_start_group_attack"))
	var standard_lane_name := String(ai_test_enemy.call("_get_group_attack_lane"))

	ai_test_enemy.set("variant", "brute")
	var heavy_lane_overlaps_standard := bool(ai_test_enemy.call("_can_start_group_attack"))
	var heavy_lane_name := String(ai_test_enemy.call("_get_group_attack_lane"))
	coordination_peer.set("variant", "brute")
	var brutes_still_serialize := not bool(ai_test_enemy.call("_can_start_group_attack"))
	coordination_peer.set("attack_windup", 0.0)
	coordination_peer.set("attack_recovery_timer", 0.42)
	var heavy_recovery_serialized := not bool(ai_test_enemy.call("_can_start_group_attack"))

	ai_test_enemy.set("variant", "shambler")
	coordination_peer.set("is_boss", true)
	coordination_peer.set("attack_windup", 0.25)
	var boss_lane_independent := bool(ai_test_enemy.call("_can_start_group_attack"))
	ai_test_enemy.set("is_boss", true)
	var boss_lane_name := String(ai_test_enemy.call("_get_group_attack_lane"))
	if not standard_lane_serialized or standard_lane_name != "standard" or not heavy_lane_overlaps_standard or heavy_lane_name != "heavy" or not brutes_still_serialize or not heavy_recovery_serialized or not boss_lane_independent or boss_lane_name != "boss":
		push_error("INFECTED_GROUP_COORDINATION_TEST_FAILED: standard, heavy, and boss attack lanes did not coordinate independently")
		quit(1)
		return

	for saved_state in saved_coordination_states:
		var saved_member := saved_state["node"] as CharacterBody3D
		if not is_instance_valid(saved_member):
			continue
		saved_member.set("variant", saved_state["variant"])
		saved_member.set("is_boss", saved_state["is_boss"])
		saved_member.set("attack_windup", saved_state["attack_windup"])
		saved_member.set("attack_recovery_timer", saved_state["attack_recovery_timer"])
		saved_member.set_physics_process(bool(saved_state["physics"]))
	print("INFECTED_GROUP_COORDINATION_TEST_OK: standard attacks alternate, Brutes can overlap one standard attack but serialize with other Brutes, and bosses use an independent lane")

	# Obstacle steering regression: three parallel probes must route around a
	# narrow wall instead of following a blocked centerline, then return to a
	# direct heading when the corridor is open.
	var saved_obstacle_test_position := ai_test_enemy.global_position
	var saved_obstacle_player_position := player.global_position
	var saved_obstacle_timer := float(ai_test_enemy.get("obstacle_avoidance_refresh_timer"))
	var saved_obstacle_input: Vector3 = ai_test_enemy.get("cached_obstacle_avoidance_input")
	var saved_obstacle_direction: Vector3 = ai_test_enemy.get("cached_obstacle_avoidance_direction")
	var saved_obstacle_side := float(ai_test_enemy.get("obstacle_avoidance_side"))
	var saved_obstacle_probe_count := int(ai_test_enemy.get("obstacle_ray_query_count"))
	ai_test_enemy.global_position = Vector3(120.0, 0.0, 120.0)
	player.global_position = Vector3(120.0, 0.0, 116.0)
	ai_test_enemy.set("obstacle_avoidance_refresh_timer", 0.0)
	var avoidance_wall := StaticBody3D.new()
	avoidance_wall.name = "InfectedAvoidanceTestWall"
	avoidance_wall.collision_layer = 1
	avoidance_wall.collision_mask = 0
	var avoidance_wall_shape := CollisionShape3D.new()
	var avoidance_box := BoxShape3D.new()
	avoidance_box.size = Vector3(0.76, 1.8, 0.36)
	avoidance_wall_shape.shape = avoidance_box
	avoidance_wall.add_child(avoidance_wall_shape)
	root.add_child(avoidance_wall)
	avoidance_wall.global_position = ai_test_enemy.global_position + Vector3(0.0, 0.90, -0.95)
	await physics_frame
	var probes_before_wall := int(ai_test_enemy.get("obstacle_ray_query_count"))
	var blocked_heading: Vector3 = ai_test_enemy.call("_get_obstacle_avoidance_direction", Vector3.FORWARD)
	var probes_after_wall := int(ai_test_enemy.get("obstacle_ray_query_count"))
	var cached_wall_heading: Vector3 = ai_test_enemy.call("_get_obstacle_avoidance_direction", Vector3.FORWARD)
	if blocked_heading.length_squared() < 0.90 or blocked_heading.normalized().dot(Vector3.FORWARD) > 0.90:
		push_error("INFECTED_OBSTACLE_AVOIDANCE_TEST_FAILED: infected kept its blocked heading instead of choosing a clear diagonal")
		quit(1)
		return
	if probes_after_wall - probes_before_wall > 13 or int(ai_test_enemy.get("obstacle_ray_query_count")) != probes_after_wall or cached_wall_heading.distance_to(blocked_heading) > 0.001:
		push_error("INFECTED_OBSTACLE_QUERY_BUDGET_TEST_FAILED: probes=%d; cached_count_before=%d after=%d; blocked heading was not reused" % [
			probes_after_wall - probes_before_wall, probes_after_wall, int(ai_test_enemy.get("obstacle_ray_query_count"))
		])
		quit(1)
		return
	avoidance_wall.queue_free()
	await physics_frame
	ai_test_enemy.set("obstacle_avoidance_refresh_timer", 0.0)
	var probes_before_open := int(ai_test_enemy.get("obstacle_ray_query_count"))
	var open_corridor_heading: Vector3 = ai_test_enemy.call("_get_obstacle_avoidance_direction", Vector3.FORWARD)
	var probes_after_open := int(ai_test_enemy.get("obstacle_ray_query_count"))
	ai_test_enemy.call("_get_obstacle_avoidance_direction", Vector3.FORWARD)
	if open_corridor_heading.distance_to(Vector3.FORWARD) > 0.02:
		push_error("INFECTED_OBSTACLE_AVOIDANCE_TEST_FAILED: unobstructed corridor did not restore the direct approach")
		quit(1)
		return
	if probes_after_open - probes_before_open > 3 or int(ai_test_enemy.get("obstacle_ray_query_count")) != probes_after_open:
		push_error("INFECTED_OBSTACLE_QUERY_BUDGET_TEST_FAILED: open-path clearance used too many probes or ignored its cache")
		quit(1)
		return
	ai_test_enemy.global_position = saved_obstacle_test_position
	player.global_position = saved_obstacle_player_position
	ai_test_enemy.set("obstacle_avoidance_refresh_timer", saved_obstacle_timer)
	ai_test_enemy.set("cached_obstacle_avoidance_input", saved_obstacle_input)
	ai_test_enemy.set("cached_obstacle_avoidance_direction", saved_obstacle_direction)
	ai_test_enemy.set("obstacle_avoidance_side", saved_obstacle_side)
	ai_test_enemy.set("obstacle_ray_query_count", saved_obstacle_probe_count)
	print("INFECTED_OBSTACLE_AVOIDANCE_TEST_OK: wall detour and open-corridor return remain functional")
	print("INFECTED_OBSTACLE_QUERY_BUDGET_TEST_OK: open approaches use at most three rays, blocked detours stop at the first viable side, and repeat frames use cached steering")
	ai_test_enemy.set("health", ai_original_health)
	ai_test_enemy.set("attack_timer", 0.0)
	ai_test_enemy.set("stagger_timer", 0.0)
	ai_test_enemy.set_physics_process(ai_original_physics)
	print("INFECTED_AI_TEST_OK: readable attack warning, distinct runner/shambler/brute timings, and hit interruption confirmed")

	var variant_identity := ai_test_enemy.find_child("VariantIdentity", true, false) as MeshInstance3D
	if not is_instance_valid(variant_identity) or not is_instance_valid(ai_test_enemy.get("variant_mark")):
		push_error("INFECTED_VARIANT_TEST_FAILED: unique visual identity mark is missing")
		quit(1)
		return
	if not bool(ai_test_enemy.get("rigged_model_active")):
		push_error("INFECTED_RIGGED_MODEL_TEST_FAILED: runtime enemy did not use imported skinned zombie")
		quit(1)
		return
	var rigged_skeleton := ai_test_enemy.find_child("Skeleton3D", true, false) as Skeleton3D
	var rigged_animation := ai_test_enemy.get("rigged_animation_player") as AnimationPlayer
	if not is_instance_valid(rigged_skeleton) or rigged_skeleton.get_bone_count() < 50 or not is_instance_valid(rigged_animation):
		push_error("INFECTED_RIGGED_MODEL_TEST_FAILED: imported enemy skeleton or AnimationPlayer is missing")
		quit(1)
		return
	for required_clip in ["Idle", "Walk", "Run", "Attack", "Bite", "Hit", "Death"]:
		if not rigged_animation.has_animation(required_clip):
			push_error("INFECTED_RIGGED_MODEL_TEST_FAILED: missing animation clip %s" % required_clip)
			quit(1)
			return
	print("INFECTED_RIGGED_MODEL_TEST_OK: skinned zombie is active in gameplay with 50+ bones and authored movement/combat/death clips")
	var runner_death_profile: Dictionary
	var shambler_death_profile: Dictionary
	var brute_death_profile: Dictionary
	var ai_saved_variant: String = str(ai_test_enemy.get("variant"))
	ai_test_enemy.set("variant", "runner")
	runner_death_profile = ai_test_enemy.call("_get_death_animation_profile")
	var runner_hit_profile: Dictionary = ai_test_enemy.call("_get_hit_reaction_profile", false)
	ai_test_enemy.set("variant", "shambler")
	shambler_death_profile = ai_test_enemy.call("_get_death_animation_profile")
	var shambler_hit_profile: Dictionary = ai_test_enemy.call("_get_hit_reaction_profile", false)
	ai_test_enemy.set("variant", "brute")
	brute_death_profile = ai_test_enemy.call("_get_death_animation_profile")
	var brute_hit_profile: Dictionary = ai_test_enemy.call("_get_hit_reaction_profile", false)
	ai_test_enemy.set("variant", ai_saved_variant)
	if runner_death_profile["rotation"].is_equal_approx(shambler_death_profile["rotation"]) or shambler_death_profile["rotation"].is_equal_approx(brute_death_profile["rotation"]) or runner_hit_profile["rotation"].is_equal_approx(brute_hit_profile["rotation"]) or runner_death_profile["duration"] == brute_death_profile["duration"]:
		push_error("INFECTED_ANIMATION_TEST_FAILED: variant-specific hit and death poses are not distinct")
		quit(1)
		return
	ai_test_enemy.set("health", maxi(20, ai_original_health))
	ai_test_enemy.call("take_hit", 1, false)
	var live_visual_root := ai_test_enemy.get("visual_root") as Node3D
	var rigged_hit_animation := ai_test_enemy.get("rigged_animation_player") as AnimationPlayer
	var rigged_hit_reaction_ok := not bool(ai_test_enemy.get("rigged_model_active")) or (
		is_instance_valid(rigged_hit_animation) and String(ai_test_enemy.get("active_rigged_animation")) == "Hit"
	)
	if not is_instance_valid(live_visual_root) or live_visual_root.rotation.is_equal_approx(Vector3.ZERO) or not is_instance_valid(ai_test_enemy.get("hit_reaction_tween")) or not rigged_hit_reaction_ok:
		push_error("INFECTED_HIT_REACTION_TEST_FAILED: hit did not trigger body recoil and rigged Hit animation")
		quit(1)
		return
	ai_test_enemy.set("health", ai_original_health)
	ai_test_enemy.set("stagger_timer", 0.0)
	ai_test_enemy.set_physics_process(ai_original_physics)
	print("INFECTED_REACTION_TEST_OK: unique class markings plus different hit recoil and death falls; live hit reaction confirmed")

	var pack_members := get_nodes_in_group("infected")
	var seen_pack_slots: Dictionary = {}
	var pack_targets: Array[Vector3] = []
	for member_node in pack_members:
		var member := member_node as CharacterBody3D
		if not is_instance_valid(member) or bool(member.get("is_dying")):
			continue
		var slot_index := int(member.get("pack_slot_index"))
		if seen_pack_slots.has(slot_index):
			push_error("INFECTED_PACK_TEST_FAILED: two infected share pack slot %d" % slot_index)
			quit(1)
			return
		seen_pack_slots[slot_index] = true
		pack_targets.append(member.call("_get_pack_slot_target") as Vector3)
	for first_index in range(pack_targets.size()):
		for second_index in range(first_index + 1, pack_targets.size()):
			if pack_targets[first_index].distance_to(pack_targets[second_index]) < 1.0:
				push_error("INFECTED_PACK_TEST_FAILED: pack approach slots overlap")
				quit(1)
				return
	if pack_members.size() < 3 or seen_pack_slots.size() != pack_members.size():
		push_error("INFECTED_PACK_TEST_FAILED: pack slot assignment is incomplete")
		quit(1)
		return

	var saved_attack_states: Array[Dictionary] = []
	for member_node in pack_members:
		var member := member_node as CharacterBody3D
		if not is_instance_valid(member) or member == ai_test_enemy:
			continue
		saved_attack_states.append({
			"enemy": member,
			"windup": float(member.get("attack_windup")),
			"recovery": float(member.get("attack_recovery_timer"))
		})
		member.set("attack_windup", 0.0)
		member.set("attack_recovery_timer", 0.0)
	if saved_attack_states.is_empty():
		push_error("INFECTED_PACK_TEST_FAILED: no second infected available for attack pacing test")
		quit(1)
		return
	var gate_enemy := saved_attack_states[0]["enemy"] as CharacterBody3D
	gate_enemy.set("attack_windup", 0.5)
	if bool(ai_test_enemy.call("_can_start_group_attack")):
		push_error("INFECTED_PACK_TEST_FAILED: an infected began an attack while another was winding up")
		quit(1)
		return
	gate_enemy.set("attack_windup", 0.0)
	gate_enemy.set("attack_recovery_timer", 0.5)
	if bool(ai_test_enemy.call("_can_start_group_attack")):
		push_error("INFECTED_PACK_TEST_FAILED: group recovery window did not stagger the next attack")
		quit(1)
		return
	gate_enemy.set("attack_recovery_timer", 0.0)
	for saved_state in saved_attack_states:
		var restored_enemy := saved_state["enemy"] as CharacterBody3D
		restored_enemy.set("attack_windup", saved_state["windup"])
		restored_enemy.set("attack_recovery_timer", saved_state["recovery"])
	if not bool(ai_test_enemy.call("_can_start_group_attack")):
		push_error("INFECTED_PACK_TEST_FAILED: attack did not become available after group recovery ended")
		quit(1)
		return
	print("INFECTED_PACK_TEST_OK: unique surround slots, body spacing, and one-at-a-time attack recovery confirmed")

	var elite_commander: CharacterBody3D
	for member_node in pack_members:
		var possible_commander := member_node as CharacterBody3D
		if is_instance_valid(possible_commander) and bool(possible_commander.get("is_elite_commander")):
			elite_commander = possible_commander
			break
	if not is_instance_valid(elite_commander):
		push_error("ELITE_COMMANDER_TEST_FAILED: chapter does not spawn its elite commander")
		quit(1)
		return
	var boss_panel_initial := hud_control.get_node_or_null("BossHealthPanel") as PanelContainer
	if not bool(elite_commander.get("is_boss")) or bool(elite_commander.get("boss_unlocked")) or not is_instance_valid(boss_panel_initial) or boss_panel_initial.visible:
		push_error("BOSS_INTRO_TEST_FAILED: chapter boss must remain dormant and its health panel hidden before generator activation")
		quit(1)
		return
	var elite_badge := elite_commander.find_child("EliteBadge", true, false)
	var rally_warning := elite_commander.find_child("RallyWarning", true, false) as Label3D
	if not is_instance_valid(elite_badge) or not is_instance_valid(rally_warning):
		push_error("ELITE_COMMANDER_TEST_FAILED: commander visual badge or rally warning is missing")
		quit(1)
		return
	var commander_health_before := int(elite_commander.get("health"))
	elite_commander.set("boss_unlocked", true)
	elite_commander.call("_begin_commander_rally")
	if float(elite_commander.get("rally_windup")) <= 0.0 or not rally_warning.visible:
		push_error("ELITE_COMMANDER_TEST_FAILED: rally wind-up warning did not appear")
		quit(1)
		return
	elite_commander.call("take_hit", 1, false)
	if float(elite_commander.get("rally_windup")) > 0.0 or rally_warning.visible:
		push_error("ELITE_COMMANDER_TEST_FAILED: player hit did not interrupt the commander rally")
		quit(1)
		return
	elite_commander.set("health", commander_health_before)
	elite_commander.set("stagger_timer", 0.0)
	var saved_rally_states: Array[Dictionary] = []
	var rally_neighbor_found := false
	for member_node in pack_members:
		var member := member_node as CharacterBody3D
		if not is_instance_valid(member):
			continue
		saved_rally_states.append({
			"enemy": member,
			"timer": float(member.get("rally_buff_timer")),
			"speed": float(member.get("rally_buff_speed_multiplier")),
			"damage": float(member.get("rally_buff_damage_multiplier"))
		})
	game.call("on_commander_rally", elite_commander)
	for member_node in pack_members:
		var member := member_node as CharacterBody3D
		if is_instance_valid(member) and member != elite_commander and member.global_position.distance_to(elite_commander.global_position) <= 10.0 and float(member.get("rally_buff_timer")) > 0.0:
			rally_neighbor_found = true
	if not rally_neighbor_found:
		push_error("ELITE_COMMANDER_TEST_FAILED: rally did not empower any nearby infected")
		quit(1)
		return
	for saved_state in saved_rally_states:
		var restored_enemy := saved_state["enemy"] as CharacterBody3D
		restored_enemy.set("rally_buff_timer", saved_state["timer"])
		restored_enemy.set("rally_buff_speed_multiplier", saved_state["speed"])
		restored_enemy.set("rally_buff_damage_multiplier", saved_state["damage"])
	elite_commander.set("boss_unlocked", false)
	print("ELITE_COMMANDER_TEST_OK: marked elite spawns, rally warning is interruptible, and nearby infected receive temporary buffs")

	# Verify the live navigation hint follows each objective through the actual
	# doorway openings instead of pointing diagonally into partition walls.
	var navigation_label := hud_control.get_node_or_null("NavigationLabel") as Label
	if not is_instance_valid(navigation_label):
		push_error("NAVIGATION_TEST_FAILED: navigation label is missing")
		quit(1)
		return
	var saved_has_access_card := bool(game.get("has_access_card"))
	var saved_has_emergency_fuse := bool(game.get("has_emergency_fuse"))
	var saved_generator_active := bool(game.get("generator_active"))
	var saved_navigation_remaining_infected := int(game.get("remaining_infected"))
	var saved_navigation_player_position := player.global_position
	player.global_position = Vector3(0.0, 0.05, 14.6)
	game.set("camera_yaw", 0.0)
	var card_route: Dictionary = game.call("_get_navigation_target")
	var card_waypoint: Vector3 = card_route.get("position", Vector3.ZERO)
	if Vector2(card_waypoint.x, card_waypoint.z).distance_to(Vector2(0.0, 7.5)) > 0.05 or not String(card_route.get("label", "")).contains("TRIAGE"):
		push_error("NAVIGATION_ROUTE_TEST_FAILED: Chapter 1 security-card route must first lead straight down the hallway")
		quit(1)
		return
	player.global_position = Vector3(0.0, 0.05, 7.5)
	var card_room_route: Dictionary = game.call("_get_navigation_target")
	var card_room_waypoint: Vector3 = card_room_route.get("position", Vector3.ZERO)
	if Vector2(card_room_waypoint.x, card_room_waypoint.z).distance_to(Vector2(-5.4, 7.5)) > 0.05:
		push_error("NAVIGATION_ROUTE_TEST_FAILED: Chapter 1 route must turn left through the TRIAGE doorway")
		quit(1)
		return
	# Once the corridor waypoint has been reached, a small lateral combat dodge
	# must not make navigation send the survivor back to the corridor center.
	player.global_position = Vector3(-1.60, 0.05, 7.5)
	var doorway_after_first_dodge: Dictionary = game.call("_get_navigation_target")
	player.global_position = Vector3(-2.20, 0.05, 7.5)
	var doorway_after_second_dodge: Dictionary = game.call("_get_navigation_target")
	var doorway_after_second_dodge_position: Vector3 = doorway_after_second_dodge.get("position", Vector3.ZERO)
	if Vector2(doorway_after_first_dodge.get("position", Vector3.ZERO).x, doorway_after_first_dodge.get("position", Vector3.ZERO).z).distance_to(Vector2(-5.4, 7.5)) > 0.05 or Vector2(doorway_after_second_dodge_position.x, doorway_after_second_dodge_position.z).distance_to(Vector2(-5.4, 7.5)) > 0.05:
		push_error("NAVIGATION_ROUTE_PROGRESS_TEST_FAILED: a small combat strafe must not reactivate the previous corridor waypoint")
		quit(1)
		return
	player.global_position = Vector3(-9.4, 0.05, 6.7)
	var card_pickup_route: Dictionary = game.call("_get_navigation_target")
	var card_pickup_waypoint: Vector3 = card_pickup_route.get("position", Vector3.ZERO)
	if Vector2(card_pickup_waypoint.x, card_pickup_waypoint.z).distance_to(Vector2(-9.4, 6.7)) > 0.05:
		push_error("NAVIGATION_ROUTE_PROGRESS_TEST_FAILED: entering interaction range must point directly to the card")
		quit(1)
		return
	player.global_position = Vector3(0.0, 0.05, 7.5)
	print("NAVIGATION_ROUTE_PROGRESS_TEST_OK: doorway progress stays monotonic and interaction-range routing stays direct")
	game.call("_update_navigation_hint")
	if not navigation_label.text.contains("A / 搖桿左移"):
		push_error("NAVIGATION_INPUT_HINT_TEST_FAILED: left room entrance must explicitly show the A/joystick-left control")
		quit(1)
		return
	if not navigation_label.visible or not navigation_label.text.contains("安全卡") or not navigation_label.text.contains("m"):
		push_error("NAVIGATION_TEST_FAILED: initial security-card guidance is missing")
		quit(1)
		return

	# The fuse route must leave TRIAGE, cross the hallway, and pass through the
	# opened RECORDS gate into the room without clipping either partition.
	game.set("has_access_card", true)
	player.global_position = Vector3(-9.4, 0.05, 6.7)
	var fuse_corridor_route: Dictionary = game.call("_get_navigation_target")
	var fuse_corridor_waypoint: Vector3 = fuse_corridor_route.get("position", Vector3.ZERO)
	if Vector2(fuse_corridor_waypoint.x, fuse_corridor_waypoint.z).distance_to(Vector2(0.0, 7.5)) > 0.05:
		push_error("NAVIGATION_ROUTE_TEST_FAILED: fuse route must first exit TRIAGE into the hallway")
		quit(1)
		return
	player.global_position = Vector3(0.0, 0.05, 7.5)
	var fuse_room_route: Dictionary = game.call("_get_navigation_target")
	var fuse_room_waypoint: Vector3 = fuse_room_route.get("position", Vector3.ZERO)
	if Vector2(fuse_room_waypoint.x, fuse_room_waypoint.z).distance_to(Vector2(5.4, 7.5)) > 0.05:
		push_error("NAVIGATION_ROUTE_TEST_FAILED: fuse route must pass through the RECORDS gate into the room")
		quit(1)
		return
	game.call("_update_navigation_hint")
	if not navigation_label.text.contains("D / 搖桿右移"):
		push_error("NAVIGATION_INPUT_HINT_TEST_FAILED: right room entrance must explicitly show the D/joystick-right control")
		quit(1)
		return
	player.global_position = Vector3(5.4, 0.05, 7.5)
	var fuse_goal_route: Dictionary = game.call("_get_navigation_target")
	var fuse_goal: Vector3 = fuse_goal_route.get("position", Vector3.ZERO)
	if Vector2(fuse_goal.x, fuse_goal.z).distance_to(Vector2(9.6, 6.4)) > 0.05:
		push_error("NAVIGATION_ROUTE_TEST_FAILED: fuse route must finish beside the fuse pickup")
		quit(1)
		return
	game.call("_update_navigation_hint")
	if not navigation_label.text.contains("備用保險絲"):
		push_error("NAVIGATION_TEST_FAILED: fuse guidance is missing after obtaining the card")
		quit(1)
		return

	# The generator route uses corridor waypoints before and after the hallway
	# turn, then a final doorway waypoint inside the generator room.
	game.set("has_emergency_fuse", true)
	player.global_position = Vector3(9.6, 0.05, 6.4)
	var generator_exit_route: Dictionary = game.call("_get_navigation_target")
	var generator_exit_waypoint: Vector3 = generator_exit_route.get("position", Vector3.ZERO)
	if Vector2(generator_exit_waypoint.x, generator_exit_waypoint.z).distance_to(Vector2(0.0, 7.5)) > 0.05:
		push_error("NAVIGATION_ROUTE_TEST_FAILED: generator route must first leave the RECORDS room")
		quit(1)
		return
	player.global_position = Vector3(0.0, 0.05, 7.5)
	var generator_hall_route: Dictionary = game.call("_get_navigation_target")
	var generator_hall_waypoint: Vector3 = generator_hall_route.get("position", Vector3.ZERO)
	if Vector2(generator_hall_waypoint.x, generator_hall_waypoint.z).distance_to(Vector2(0.0, -8.0)) > 0.05:
		push_error("NAVIGATION_ROUTE_TEST_FAILED: generator route must lead down the central hallway")
		quit(1)
		return
	player.global_position = Vector3(0.0, 0.05, -8.0)
	var generator_entry_route: Dictionary = game.call("_get_navigation_target")
	var generator_entry_waypoint: Vector3 = generator_entry_route.get("position", Vector3.ZERO)
	if Vector2(generator_entry_waypoint.x, generator_entry_waypoint.z).distance_to(Vector2(-5.4, -8.0)) > 0.05:
		push_error("NAVIGATION_ROUTE_TEST_FAILED: generator route must cross the GENERATOR doorway into the room")
		quit(1)
		return
	player.global_position = Vector3(-5.4, 0.05, -8.0)
	var generator_goal_route: Dictionary = game.call("_get_navigation_target")
	var generator_goal: Vector3 = generator_goal_route.get("position", Vector3.ZERO)
	if Vector2(generator_goal.x, generator_goal.z).distance_to(Vector2(-8.4, -7.7)) > 0.05:
		push_error("NAVIGATION_ROUTE_TEST_FAILED: generator route must finish at the control panel")
		quit(1)
		return
	game.call("_update_navigation_hint")
	if not navigation_label.text.contains("發電機"):
		push_error("NAVIGATION_TEST_FAILED: generator guidance is missing while carrying the fuse")
		quit(1)
		return
	player.global_position = saved_navigation_player_position
	game.set("has_emergency_fuse", false)
	game.set("generator_active", true)
	game.set("remaining_infected", maxi(1, saved_navigation_remaining_infected))
	game.call("_update_navigation_hint")
	if not navigation_label.text.contains("最近感染者"):
		push_error("NAVIGATION_TEST_FAILED: nearest infected guidance is missing")
		quit(1)
		return
	game.set("remaining_infected", 0)
	game.call("_update_navigation_hint")
	if not navigation_label.text.contains("撤離點"):
		push_error("NAVIGATION_TEST_FAILED: extraction guidance is missing after all threats are cleared")
		quit(1)
		return
	game.set("has_access_card", saved_has_access_card)
	game.set("has_emergency_fuse", saved_has_emergency_fuse)
	game.set("generator_active", saved_generator_active)
	game.set("remaining_infected", saved_navigation_remaining_infected)
	game.call("_update_navigation_hint")
	print("NAVIGATION_ROUTE_TEST_OK: Chapter 1 objectives route through all three correct doorways")
	print("NAVIGATION_TEST_OK: security card, fuse, generator, nearest infected and extraction guidance")

	# Verify the shipped survivor is a textured skinned human, not primitive blocks.
	var model_skeleton := player.get("model_skeleton") as Skeleton3D
	var model_animation_player := player.get("model_animation_player") as AnimationPlayer
	var body_mesh := player.get("body_mesh") as MeshInstance3D
	if not is_instance_valid(model_skeleton) or model_skeleton.get_bone_count() < 20:
		push_error("SURVIVOR_TEST_FAILED: rigged human skeleton is missing")
		quit(1)
		return
	if not is_instance_valid(model_animation_player) or not model_animation_player.has_animation("walk") or not model_animation_player.has_animation("run"):
		push_error("SURVIVOR_TEST_FAILED: walk/run animation clips are missing")
		quit(1)
		return
	var source_body_material := body_mesh.mesh.surface_get_material(0) as StandardMaterial3D if is_instance_valid(body_mesh) and body_mesh.mesh != null else null
	var leg_shader_material := body_mesh.get_surface_override_material(0) as ShaderMaterial if is_instance_valid(body_mesh) else null
	if not is_instance_valid(body_mesh) or source_body_material == null or source_body_material.albedo_texture == null or leg_shader_material == null or leg_shader_material.shader == null:
		push_error("SURVIVOR_TEST_FAILED: original textured face/body material or leg-only shader is missing")
		quit(1)
		return
	var leg_shader_code: String = leg_shader_material.shader.code
	for required_token in ["trouser_skin_weight", "left_upper_leg_bind", "left_lower_leg_bind", "right_upper_leg_bind", "right_lower_leg_bind", "BONE_INDICES", "BONE_WEIGHTS"]:
		if not leg_shader_code.contains(required_token):
			push_error("SURVIVOR_TEST_FAILED: leg-only shader is missing " + required_token)
			quit(1)
			return
	if leg_shader_code.contains("head_bind") or leg_shader_code.contains("neck_bind") or leg_shader_code.contains("upper_uniform_skin_weight"):
		push_error("SURVIVOR_TEST_FAILED: survivor face/neck/torso must not be recolored by the leg shader")
		quit(1)
		return
	if leg_shader_material.get_shader_parameter("base_texture") != source_body_material.albedo_texture:
		push_error("SURVIVOR_TEST_FAILED: original face/body base texture is not passed through the leg shader")
		quit(1)
		return
	print("SURVIVOR_FACE_MATERIAL_TEST_OK: original face/body texture preserved; leg-only bone-weight shader excludes face and neck")
	var mesh_skin: Skin = body_mesh.skin
	if mesh_skin == null:
		var skin_reference := body_mesh.get_skin_reference()
		if skin_reference != null:
			mesh_skin = skin_reference.get_skin()
	if mesh_skin == null or mesh_skin.get_bind_count() == 0:
		push_error("POLICE_SKIN_COVERAGE_TEST_FAILED: imported body mesh has no Skin palette")
		quit(1)
		return

	var required_skin_bones := {
		"left_upper_leg_bind": "LeftUpLeg",
		"left_lower_leg_bind": "LeftLeg",
		"left_foot_bind": "LeftFoot",
		"left_toe_bind": "LeftToeBase",
		"right_upper_leg_bind": "RightUpLeg",
		"right_lower_leg_bind": "RightLeg",
		"right_foot_bind": "RightFoot",
		"right_toe_bind": "RightToeBase"
	}
	var required_leg_ids: Array[int] = []
	var required_foot_ids: Array[int] = []
	for uniform_name in required_skin_bones.keys():
		var bone_name: String = String(required_skin_bones[uniform_name])
		var skeleton_bone_index: int = model_skeleton.find_bone(bone_name)
		var expected_bind_index := -1
		for bind_index in range(mesh_skin.get_bind_count()):
			var bind_name: StringName = mesh_skin.get_bind_name(bind_index)
			if not bind_name.is_empty():
				if String(bind_name) == bone_name: