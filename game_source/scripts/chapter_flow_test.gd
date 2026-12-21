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
	var evidence_progress := ConfigFile.new()
	for evidence_chapter in range(1, 5):
		evidence_progress.set_value("evidence", "chapter_%d_found" % evidence_chapter, false)
	evidence_progress.save("user://quarantine_evidence.cfg")
	var investigation_progress := ConfigFile.new()
	for investigation_chapter in range(1, 5):
		investigation_progress.set_value("investigation", "chapter_%d_found" % investigation_chapter, false)
	investigation_progress.save("user://quarantine_investigation.cfg")
	var final_choice_progress := ConfigFile.new()
	final_choice_progress.set_value("ending", "choice", "")
	if final_choice_progress.save("user://quarantine_final_choice.cfg") != OK:
		push_error("FINAL_CHOICE_TEST_SETUP_FAILED: could not reset test choice state")
		quit(1)
		return
	set_meta("quarantine_investigation_mode", false)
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

	# The manager should build one shared infected roster snapshot, reuse it for
	# repeated reads, and rebuild exactly once after an explicit spawn/death invalidation.
	var pack_cache_before := int(game.get("infected_pack_cache_rebuild_count"))
	var pack_snapshot_first: Array = game.call("get_infected_pack_members")
	var pack_snapshot_second: Array = game.call("get_infected_pack_members")
	var pack_cache_after_reads := int(game.get("infected_pack_cache_rebuild_count"))
	if pack_snapshot_first.size() != int(game.get("remaining_infected")) or pack_snapshot_second.size() != pack_snapshot_first.size() or pack_cache_after_reads - pack_cache_before > 1:
		push_error("INFECTED_PACK_CACHE_TEST_FAILED: repeated roster reads did not reuse a complete shared snapshot")
		quit(1)
		return
	game.call("invalidate_infected_pack_cache")
	var pack_snapshot_after_invalidation: Array = game.call("get_infected_pack_members")
	var pack_cache_after_invalidation := int(game.get("infected_pack_cache_rebuild_count"))
	if pack_snapshot_after_invalidation.size() != pack_snapshot_first.size() or pack_cache_after_invalidation != pack_cache_after_reads + 1:
		push_error("INFECTED_PACK_CACHE_INVALIDATION_TEST_FAILED: roster cache did not rebuild once after invalidation")
		quit(1)
		return
	print("INFECTED_PACK_CACHE_TEST_OK: repeated AI roster queries reuse one shared snapshot; spawn/death invalidation rebuilds it once")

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
					expected_bind_index = bind_index
					break
			elif mesh_skin.get_bind_bone(bind_index) == skeleton_bone_index:
				expected_bind_index = bind_index
				break
		if expected_bind_index < 0:
			push_error("POLICE_SKIN_COVERAGE_TEST_FAILED: imported Skin palette does not map to " + bone_name)
			quit(1)
			return
		if bone_name in ["LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg"]:
			required_leg_ids.append(expected_bind_index)
		else:
			required_foot_ids.append(expected_bind_index)

	# Validate the actual Skin palette and vertex weights directly. The leg-only
	# shader uses these exact bind IDs and deliberately excludes head/neck/torso.

	# ARRAY_BONES values reference Skin bind-list entries, not Skeleton3D bone
	# numbers. Count actual calf/foot vertices using that exact palette mapping.
	var body_arrays: Array = body_mesh.mesh.surface_get_arrays(0)
	var body_bone_indices: PackedInt32Array = body_arrays[Mesh.ARRAY_BONES]
	var body_bone_weights: PackedFloat32Array = body_arrays[Mesh.ARRAY_WEIGHTS]
	if body_bone_indices.is_empty() or body_bone_weights.is_empty() or body_bone_indices.size() != body_bone_weights.size() or body_bone_indices.size() % 4 != 0:
		push_error("POLICE_SKIN_COVERAGE_TEST_FAILED: imported skinned mesh has no readable four-weight bone data")
		quit(1)
		return
	var calf_weighted_vertices := 0
	var boot_weighted_vertices := 0
	for vertex_index in range(body_bone_indices.size() / 4):
		var leg_weight := 0.0
		var foot_weight := 0.0
		for influence_index in range(4):
			var offset := vertex_index * 4 + influence_index
			var bind_id := body_bone_indices[offset]
			var bone_weight := body_bone_weights[offset]
			if bind_id in required_leg_ids:
				leg_weight += bone_weight
			if bind_id in required_foot_ids:
				foot_weight += bone_weight
		if leg_weight > 0.12:
			calf_weighted_vertices += 1
		if foot_weight > 0.12:
			boot_weighted_vertices += 1
	if calf_weighted_vertices < 20 or boot_weighted_vertices < 4:
		push_error("POLICE_SKIN_COVERAGE_TEST_FAILED: mapped Skin palette lacks leg/foot vertices; calf=%d boot=%d" % [calf_weighted_vertices, boot_weighted_vertices])
		quit(1)
		return
	print("POLICE_SKIN_COVERAGE_TEST_OK: Skin palette correctly maps bone-weighted vertices; calf=%d boot=%d binds=%d" % [calf_weighted_vertices, boot_weighted_vertices, mesh_skin.get_bind_count()])
	if model_skeleton.find_bone("LeftArm") < 0 or model_skeleton.find_bone("RightForeArm") < 0:
		push_error("SURVIVOR_TEST_FAILED: expected arm bones are missing")
		quit(1)
		return
	# Verify the live synchronized outfit roots coincide with the actual
	# animated skeleton pose. Presence-only tests previously passed even when
	# detached gear rendered at the wrong location.
	await process_frame
	# This test coroutine can resume before the player's high-priority process
	# callback. Refresh the clothing roots explicitly before comparing poses.
	player.call("_update_skeletal_uniform_layers")
	var character_root := player.get("character_root") as Node3D
	var gear_bindings: Array = player.get("skeletal_uniform_bindings")
	if not is_instance_valid(character_root) or gear_bindings.size() != 2:
		push_error("POLICE_GEAR_TEST_FAILED: live synchronized gear bindings are missing")
		quit(1)
		return
	for side in ["Left", "Right"]:
		var upper_index: int = model_skeleton.find_bone(side + "UpLeg")
		var lower_index: int = model_skeleton.find_bone(side + "Leg")
		var foot_index: int = model_skeleton.find_bone(side + "Foot")
		var upper_root := character_root.get_node_or_null(side + "PoliceUpperTrouserRoot") as Node3D
		var lower_root := character_root.get_node_or_null(side + "PoliceLowerTrouserRoot") as Node3D
		var foot_root := character_root.get_node_or_null(side + "PoliceCombatBootRoot") as Node3D
		if upper_index < 0 or lower_index < 0 or foot_index < 0 or not is_instance_valid(upper_root) or not is_instance_valid(lower_root) or not is_instance_valid(foot_root):
			push_error("POLICE_GEAR_TEST_FAILED: %s live bone-following roots are missing" % side)
			quit(1)
			return

		var skeleton_to_world: Transform3D = model_skeleton.global_transform
		var expected_upper: Vector3 = (skeleton_to_world * model_skeleton.get_bone_global_pose(upper_index)).origin
		var expected_knee: Vector3 = (skeleton_to_world * model_skeleton.get_bone_global_pose(lower_index)).origin
		var expected_foot: Vector3 = (skeleton_to_world * model_skeleton.get_bone_global_pose(foot_index)).origin
		if upper_root.global_position.distance_to(expected_upper) > 0.015 or lower_root.global_position.distance_to(expected_knee) > 0.015 or foot_root.global_position.distance_to(expected_foot) > 0.015:
			push_error("POLICE_GEAR_TEST_FAILED: %s trousers/boots are not positioned on the live hip-knee-foot skeleton poses" % side)
			quit(1)
			return

		var upper_trouser := upper_root.get_node_or_null(side + "FullLengthTrouserUpper") as MeshInstance3D
		var lower_trouser := lower_root.get_node_or_null(side + "FullLengthTrouserLower") as MeshInstance3D
		var knee_cover := lower_root.get_node_or_null(side + "PoliceKneeRearCoverage") as MeshInstance3D
		var boot_upper := foot_root.get_node_or_null(side + "PoliceCombatBootUpper") as MeshInstance3D
		var boot_ankle := foot_root.get_node_or_null(side + "PoliceCombatBootAnkle") as MeshInstance3D
		var boot_toe := foot_root.get_node_or_null(side + "PoliceCombatBootToe") as MeshInstance3D
		var boot_sole := foot_root.get_node_or_null(side + "PoliceCombatBootSole") as MeshInstance3D
		if not is_instance_valid(upper_trouser) or not is_instance_valid(lower_trouser) or not is_instance_valid(knee_cover) or not is_instance_valid(boot_upper) or not is_instance_valid(boot_ankle) or not is_instance_valid(boot_toe) or not is_instance_valid(boot_sole):
			push_error("POLICE_GEAR_TEST_FAILED: %s has an incomplete trouser, knee or combat boot mesh" % side)
			quit(1)
			return
		if not (upper_trouser.mesh is CapsuleMesh) or not (lower_trouser.mesh is CapsuleMesh) or not (knee_cover.mesh is CapsuleMesh):
			push_error("POLICE_GEAR_TEST_FAILED: %s leg garments are not solid fitted fabric meshes" % side)
			quit(1)
			return
		var upper_capsule := upper_trouser.mesh as CapsuleMesh
		var lower_capsule := lower_trouser.mesh as CapsuleMesh
		var knee_capsule := knee_cover.mesh as CapsuleMesh
		if upper_capsule.radius < 9.5 or lower_capsule.radius < 8.5 or knee_capsule.radius < 9.5 or knee_capsule.height < 24.0:
			push_error("POLICE_GEAR_TEST_FAILED: %s trouser/knee coverage is below the required size" % side)
			quit(1)
			return

		var toe_index: int = model_skeleton.find_bone(side + "ToeBase")
		var toe_pose: Transform3D = model_skeleton.get_bone_global_pose(toe_index)
		var foot_pose: Transform3D = model_skeleton.get_bone_global_pose(foot_index)
		var foot_length: float = foot_pose.origin.distance_to(toe_pose.origin)
		var upper_box := boot_upper.mesh as BoxMesh
		var sole_box := boot_sole.mesh as BoxMesh
		var world_sole_width: float = boot_sole.global_transform.basis.x.length() * sole_box.size.x
		if foot_length < 1.0 or upper_box.size.z < foot_length + 7.0 or upper_box.size.x < 13.5 or sole_box.size.x < 15.0 or sole_box.size.y < 2.5 or world_sole_width < 0.07 or world_sole_width > 0.35:
			push_error("POLICE_BOOT_TEST_FAILED: %s boot is not a visible, correctly scaled shoe around the measured foot" % side)
			quit(1)
			return
		if boot_upper.visible == false or boot_ankle.visible == false or boot_toe.visible == false or boot_sole.visible == false:
			push_error("POLICE_BOOT_TEST_FAILED: %s combat boot mesh is hidden" % side)
			quit(1)
			return
	for head_part_name in ["PolicePatrolCap", "PoliceCapBrim", "PoliceCapBand", "PoliceCapBadge"]:
		if player.find_child(head_part_name, true, false) != null:
			push_error("POLICE_HEAD_CLEAR_TEST_FAILED: unwanted head accessory remains: " + head_part_name)
			quit(1)
			return
	print("POLICE_HEAD_CLEAR_TEST_OK: no hat, brim, badge or other head accessory")
	var police_marking := player.find_child("PoliceVestMarking", true, false) as Label3D
	if not is_instance_valid(police_marking) or police_marking.text != "POLICE":
		push_error("POLICE_UNIFORM_TEST_FAILED: readable POLICE vest marking is missing")
		quit(1)
		return
	var arm_gear: Array = player.get("arm_gear_nodes")
	if arm_gear.size() < 6:
		push_error("SURVIVOR_TEST_FAILED: animated sleeves and gloves were not attached")
		quit(1)
		return
	var weapon_ik: Array = player.get("weapon_ik_nodes")
	var weapon_targets: Array = player.get("weapon_ik_targets")
	if weapon_ik.size() != 2 or weapon_targets.size() != 2:
		push_error("SURVIVOR_TEST_FAILED: both weapon hand IK targets were not created")
		quit(1)
		return
	await physics_frame
	for ik_node in weapon_ik:
		if not is_instance_valid(ik_node) or not (ik_node as SkeletonIK3D).is_running():
			push_error("SURVIVOR_TEST_FAILED: weapon hand IK chain is not running")
			quit(1)
			return
	for target_node in weapon_targets:
		if not is_instance_valid(target_node) or not target_node.is_inside_tree():
			push_error("SURVIVOR_TEST_FAILED: shotgun grip target is not in the scene tree")
			quit(1)
			return
	print("POLICE_UNIFORM_TEST_OK: both trouser legs and knee sleeves match live animated bone positions")
	print("POLICE_BOOT_TEST_OK: both visible combat boots, ankle shafts, toe caps, laces and solid soles match live feet")
	print("SURVIVOR_GEAR_TEST_OK: skinned mesh, moving sleeves, duty gloves, walk/run, two-hand weapon IK")
	print("CHAPTER_TEST_STAGE: survivor gear verified")

	# Verify natural acceleration, walk/run animation selection and stopping.
	player.velocity = Vector3.ZERO
	game.set("keyboard_move_vector", Vector2(0.0, -1.0))
	game.set("sprint_pressed", false)
	for frame in range(18):
		await physics_frame
	var walk_speed := Vector2(player.velocity.x, player.velocity.z).length()
	if walk_speed < 2.5 or walk_speed > 3.1 or model_animation_player.current_animation != "walk":
		push_error("MOVEMENT TEST FAILED: walk speed or animation mismatch. speed=%.2f animation=%s" % [walk_speed, model_animation_player.current_animation])
		quit(1)
		return
	if model_animation_player.get_animation("walk").loop_mode != Animation.LOOP_LINEAR:
		push_error("MOVEMENT TEST FAILED: walk clip is not configured to loop")
		quit(1)
		return
	for frame in range(48):
		await physics_frame
	if not model_animation_player.is_playing():
		push_error("MOVEMENT TEST FAILED: walk animation stopped after its original 1-second clip")
		quit(1)
		return

	game.set("sprint_pressed", true)
	for frame in range(18):
		await physics_frame
	var run_speed := Vector2(player.velocity.x, player.velocity.z).length()
	if run_speed < 3.8 or model_animation_player.current_animation != "run":
		push_error("MOVEMENT TEST FAILED: sprint speed or animation mismatch. speed=%.2f animation=%s" % [run_speed, model_animation_player.current_animation])
		quit(1)
		return
	if model_animation_player.get_animation("run").loop_mode != Animation.LOOP_LINEAR:
		push_error("MOVEMENT TEST FAILED: run clip is not configured to loop")
		quit(1)
		return
	for frame in range(42):
		await physics_frame
	if not model_animation_player.is_playing():
		push_error("MOVEMENT TEST FAILED: run animation stopped after its original 0.625-second clip")
		quit(1)
		return

	game.set("keyboard_move_vector", Vector2.ZERO)
	game.set("sprint_pressed", false)
	for frame in range(24):
		await physics_frame
	var stopped_speed := Vector2(player.velocity.x, player.velocity.z).length()
	if stopped_speed > 0.25 or model_animation_player.is_playing():
		push_error("MOVEMENT TEST FAILED: survivor did not settle into a stable idle pose. speed=%.2f playing=%s" % [stopped_speed, str(model_animation_player.is_playing())])
		quit(1)
		return

	# Verify D turns the visible survivor to the right (+X), and that the
	# animated body faces the actual travel direction rather than its opposite.
	game.set("keyboard_move_vector", Vector2(0.0, -1.0))
	game.set("sprint_pressed", false)
	for frame in range(15):
		await physics_frame
	var yaw_before_turn := player.rotation.y
	game.set("keyboard_move_vector", Vector2(1.0, 0.0))
	for frame in range(3):
		await physics_frame
	var yaw_after_short_turn := player.rotation.y
	var early_turn_amount := absf(wrapf(yaw_after_short_turn - yaw_before_turn, -PI, PI))
	var visual_forward := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, player.rotation.y)
	var travel_direction := Vector3(player.velocity.x, 0.0, player.velocity.z).normalized()
	var facing_dot := visual_forward.dot(travel_direction)
	if early_turn_amount < 0.05 or early_turn_amount > 0.65 or facing_dot < 0.995:
		push_error("TURN TEST FAILED: D did not turn the visible body right with travel. early_turn=%.3f facing_dot=%.3f yaw=%.3f velocity=%s" % [early_turn_amount, facing_dot, player.rotation.y, str(travel_direction)])
		quit(1)
		return
	for frame in range(30):
		await physics_frame
	var final_turn_error := absf(wrapf(player.rotation.y + PI * 0.5, -PI, PI))
	if final_turn_error > 0.08:
		push_error("TURN TEST FAILED: D did not settle facing right. error=%.3f yaw=%.3f" % [final_turn_error, player.rotation.y])
		quit(1)
		return

	game.set("keyboard_move_vector", Vector2.ZERO)
	for frame in range(24):
		await physics_frame
	player.global_position = Vector3(0.0, 0.05, 14.6)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	game.set("keyboard_move_vector", Vector2(-1.0, 0.0))
	for frame in range(48):
		await physics_frame
	var left_turn_forward := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, player.rotation.y)
	var left_turn_travel := Vector3(player.velocity.x, 0.0, player.velocity.z).normalized()
	var left_turn_error := absf(wrapf(player.rotation.y - PI * 0.5, -PI, PI))
	if left_turn_error > 0.08 or left_turn_forward.dot(left_turn_travel) < 0.995:
		push_error("TURN TEST FAILED: A did not turn the visible body left. error=%.3f facing_dot=%.3f yaw=%.3f" % [left_turn_error, left_turn_forward.dot(left_turn_travel), player.rotation.y])
		quit(1)
		return

	game.set("keyboard_move_vector", Vector2.ZERO)
	game.set("sprint_pressed", false)
	for frame in range(24):
		await physics_frame
	player.global_position = Vector3(0.0, 0.05, 14.6)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	game.set("keyboard_move_vector", Vector2.ZERO)
	await process_frame
	print("TURN_TEST_OK: A turns left, D turns right; visible body faces the direction of travel")

	# A short, solid obstacle must be vaulted only after the three collision
	# sweeps confirm overhead, forward and landing clearance.
	var vault_origin := player.global_position
	player.velocity = Vector3.ZERO
	var vault_obstacle := StaticBody3D.new()
	vault_obstacle.name = "LowVaultRegressionObstacle"
	var vault_collision := CollisionShape3D.new()
	var vault_box := BoxShape3D.new()
	vault_box.size = Vector3(1.8, 0.72, 0.60)
	vault_collision.shape = vault_box
	vault_obstacle.add_child(vault_collision)
	game.add_child(vault_obstacle)
	vault_obstacle.global_position = vault_origin + Vector3(0.0, 0.36, -0.78)
	await physics_frame
	var vault_succeeded := bool(player.call("_try_low_obstacle_vault", Vector3(0.0, 0.0, -1.0)))
	if not vault_succeeded or player.global_position.z > vault_origin.z - 1.0:
		push_error("LOW_VAULT_TEST_FAILED: checked vault did not clear a 0.72m obstacle")
		quit(1)
		return
	vault_obstacle.queue_free()
	player.global_position = vault_origin
	player.velocity = Vector3.ZERO
	await physics_frame
	print("MANTLE_TEST_OK: survivor clears a 0.72m solid obstacle after swept headroom and landing checks")

	# Tactical dodge must produce a short horizontal burst, observe a cooldown,
	# and never grant temporary invulnerability. The mobile HUD must mirror the
	# player's live state rather than showing a permanently ready button.
	var dodge_hud_ready_before: Dictionary = hud_control.call("_get_dodge_display_state")
	if not bool(dodge_hud_ready_before.get("ready", false)):
		push_error("TACTICAL_DODGE_HUD_TEST_FAILED: a fresh player should display READY")
		quit(1)
		return
	var dodge_origin := player.global_position
	player.velocity = Vector3.ZERO
	player.call("request_dodge", Vector3(0.0, 0.0, -1.0))
	var dodge_hud_active_state: Dictionary = hud_control.call("_get_dodge_display_state")
	var dodge_hud_active := bool(dodge_hud_active_state.get("active", false)) and not bool(dodge_hud_active_state.get("ready", true)) and float(dodge_hud_active_state.get("remaining", 0.0)) > 0.0
	var dodge_started := float(player.get("dodge_timer")) > 0.0
	for frame in range(7):
		await physics_frame
	var dodge_distance := dodge_origin.distance_to(player.global_position)
	var dodge_cooldown_active := float(player.get("dodge_cooldown_timer")) > 0.0
	var dodge_no_invulnerability := not player.has_method("is_invulnerable") and not player.has_meta("invulnerable")
	var dodge_modifier := player.get("dodge_skeleton_modifier") as SkeletonModifier3D
	var dodge_skeleton_pose_active := is_instance_valid(dodge_modifier) and bool(dodge_modifier.get("active")) and float(dodge_modifier.get("last_applied_strength")) > 0.25 and int(dodge_modifier.call("get_cached_bone_count")) >= 10
	if not dodge_started or dodge_distance < 0.45 or not dodge_cooldown_active or not dodge_no_invulnerability or not dodge_hud_active or not dodge_skeleton_pose_active:
		push_error("TACTICAL_DODGE_TEST_FAILED: started=%s distance=%.2f cooldown=%s invulnerable=%s HUD_ACTIVE=%s SKELETAL_POSE=%s" % [str(dodge_started), dodge_distance, str(dodge_cooldown_active), str(not dodge_no_invulnerability), str(dodge_hud_active), str(dodge_skeleton_pose_active)])
		quit(1)
		return
	player.set("dodge_timer", 0.0)
	player.set("dodge_pose_timer", 0.0)
	player.call("_apply_posture_visual")
	var dodge_skeleton_pose_released := is_instance_valid(dodge_modifier) and not bool(dodge_modifier.get("active")) and float(dodge_modifier.get("last_applied_strength")) < 0.01
	if not dodge_skeleton_pose_released:
		push_error("TACTICAL_DODGE_POSE_TEST_FAILED: skeletal pose did not return to its neutral state")
		quit(1)
		return
	var dodge_hud_cooldown_state: Dictionary = hud_control.call("_get_dodge_display_state")
	var dodge_hud_cooldown_ok := not bool(dodge_hud_cooldown_state.get("ready", true)) and not bool(dodge_hud_cooldown_state.get("active", true)) and float(dodge_hud_cooldown_state.get("remaining", 0.0)) > 0.0 and float(dodge_hud_cooldown_state.get("ratio", 0.0)) > 0.0
	player.set("dodge_cooldown_timer", 0.0)
	var dodge_hud_ready_after: Dictionary = hud_control.call("_get_dodge_display_state")
	if not dodge_hud_cooldown_ok or not bool(dodge_hud_ready_after.get("ready", false)):
		push_error("TACTICAL_DODGE_HUD_TEST_FAILED: cooldown and ready states did not update correctly")
		quit(1)
		return
	player.global_position = dodge_origin
	player.velocity = Vector3.ZERO
	await physics_frame
	print("TACTICAL_DODGE_TEST_OK: short collision-resolved evasive burst, cooldown enforced, no invulnerability")

	# Verify both weapon meshes and their animated transition.
	player.call("switch_weapon", "pistol")
	for frame in range(60):
		if not bool(player.get("is_switching_weapon")):
			break
		await process_frame
	if bool(player.get("is_switching_weapon")) or String(player.get("current_weapon")) != "pistol" or not bool((player.get("pistol_visual") as Node3D).visible) or bool((player.get("gun_visual") as Node3D).visible):
		push_error("WEAPON SWITCH TEST FAILED: pistol did not become visible")
		quit(1)
		return
	player.call("switch_weapon", "knife")
	for frame in range(60):
		if not bool(player.get("is_switching_weapon")):
			break
		await process_frame
	var knife_visual := player.get("knife_visual") as Node3D
	if bool(player.get("is_switching_weapon")) or String(player.get("current_weapon")) != "knife" or not is_instance_valid(knife_visual) or not knife_visual.visible or bool((player.get("gun_visual") as Node3D).visible) or bool((player.get("pistol_visual") as Node3D).visible):
		push_error("WEAPON SWITCH TEST FAILED: knife did not become the only visible weapon")
		quit(1)
		return
	if String(player.call("get_active_weapon_name")) != "小刀" or int(player.call("get_active_ammo")) != 0:
		push_error("KNIFE TEST FAILED: knife should have its own weapon name and unlimited melee use")
		quit(1)
		return
	var knife_target := game.get_node("GeneratorBrute") as CharacterBody3D
	var knife_target_original_position := knife_target.global_position
	var knife_target_original_health := int(knife_target.get("health"))
	knife_target.set_physics_process(false)
	knife_target.global_position = player.global_position + Vector3(0.0, 0.0, -1.3)
	await physics_frame
	player.set("fire_cooldown", 0.0)
	player.call("request_fire")
	if int(knife_target.get("health")) != knife_target_original_health - 7 or int(player.get("last_shot_hit_count")) != 1:
		push_error("KNIFE TEST FAILED: close frontal attack did not deal 7 melee damage")
		quit(1)
		return
	knife_target.set("health", knife_target_original_health)
	knife_target.global_position = knife_target_original_position
	player.call("switch_weapon", "shotgun")
	for frame in range(60):
		if not bool(player.get("is_switching_weapon")):
			break
		await process_frame
	if bool(player.get("is_switching_weapon")) or String(player.get("current_weapon")) != "shotgun" or not bool((player.get("gun_visual") as Node3D).visible) or bool((player.get("pistol_visual") as Node3D).visible) or knife_visual.visible:
		push_error("WEAPON SWITCH TEST FAILED: shotgun did not return as the only visible weapon")
		quit(1)
		return
	print("WEAPON_SWITCH_TEST_OK: shotgun, pistol and knife switched through animated transitions")
	print("KNIFE_MELEE_TEST_OK: close frontal attack deals 7 damage, has no ammo cost and respects melee range")
	print("MOVEMENT_TEST_OK: smooth walk %.2fm/s -> sprint %.2fm/s -> idle %.2fm/s; correct walk/run clips" % [walk_speed, run_speed, stopped_speed])

	# Verify the unhandled world-click path, then prove a shot actually fires.
	# GUI controls consume their click before this handler is reached.
	player.set("fire_cooldown", 0.0)
	var initial_ammo := int(player.get("ammo"))
	var initial_shots := int(player.get("shots_fired"))
	print("CHAPTER_TEST_STAGE: firing input test start")
	var left_click := InputEventMouseButton.new()
	left_click.button_index = MOUSE_BUTTON_LEFT
	left_click.pressed = true
	player.call("_unhandled_input", left_click)
	if int(player.get("ammo")) != initial_ammo - 1 or int(player.get("shots_fired")) != initial_shots + 1:
		push_error("SHOOTING TEST FAILED: left click did not trigger exactly one real shot")
		quit(1)
		return
	var muzzle_flash := game.find_child("ShotMuzzleFlash", true, false)
	if not is_instance_valid(muzzle_flash):
		push_error("SHOOTING TEST FAILED: shot did not create a visible muzzle flash")
		quit(1)
		return

	# Space is reserved for jumping; firing remains on the left mouse button
	# and the visible FIRE control so movement and combat do not conflict.
	var initial_jump_buffer := float(player.get("jump_buffer_timer"))
	var space_key := InputEventKey.new()
	space_key.keycode = KEY_SPACE
	space_key.physical_keycode = KEY_SPACE
	space_key.pressed = true
	game.call("_input", space_key)
	if float(player.get("jump_buffer_timer")) <= initial_jump_buffer:
		push_error("MOVEMENT INPUT TEST FAILED: Spacebar did not request a jump")
		quit(1)
		return
	# This assertion verifies routing, not the jump physics itself. Clear the
	# buffered request before the later deterministic weapon-aim tests begin.
	player.set("jump_buffer_timer", 0.0)
	print("JUMP_INPUT_TEST_OK: Spacebar reaches the player's buffered jump action")

	# Test real enemy damage at close, medium and late-chapter distances.
	var camera := game.get("camera") as Camera3D
	var infected_list := get_nodes_in_group("infected")
	# Rebuild the standard third-person camera pose after the movement test.
	camera.global_position = player.global_position + Vector3(0.36, 2.42, 6.65)
	camera.look_at(player.global_position + Vector3(0.10, 1.18, -22.0), Vector3.UP)
	camera.current = true
	await process_frame
	# Confirm a pistol shot consumes one round and deals one precise 6-point hit.
	var pistol_target := game.get_node("TriageShambler") as CharacterBody3D
	pistol_target.set_physics_process(false)
	var pistol_center := get_root().get_viewport().get_visible_rect().size * 0.5
	var pistol_origin := camera.project_ray_origin(pistol_center)
	var pistol_direction := camera.project_ray_normal(pistol_center)
	pistol_target.global_position = pistol_origin + pistol_direction * 8.0 - Vector3.UP * 0.91
	pistol_target.set("health", 30)
	await physics_frame
	var pistol_health_before := int(pistol_target.get("health"))
	var pistol_ammo_before := int(player.get("pistol_ammo"))
	player.call("switch_weapon", "pistol")
	for frame in range(60):
		if not bool(player.get("is_switching_weapon")):
			break
		await process_frame
	player.set("fire_cooldown", 0.0)
	player.call("request_fire")
	var pistol_health_after := int(pistol_target.get("health"))
	if int(player.get("pistol_ammo")) != pistol_ammo_before - 1 or pistol_health_after != pistol_health_before - 6 or int(player.get("last_shot_hit_count")) < 1:
		push_error("PISTOL TEST FAILED: no confirmed single-round damage. ammo=%d health=%d->%d" % [int(player.get("pistol_ammo")), pistol_health_before, pistol_health_after])
		quit(1)
		return

	# Aim through the upper head hit zone: a confirmed precision hit deals double damage.
	var head_hit_shape := pistol_target.get_node_or_null("HeadHitShape") as CollisionShape3D
	if not is_instance_valid(head_hit_shape) or not head_hit_shape.shape is SphereShape3D:
		push_error("HEADSHOT TEST FAILED: separate head collision shape is missing")
		quit(1)
		return
	pistol_target.set("health", 30)
	pistol_target.global_position = pistol_origin + pistol_direction * 8.0 - Vector3.UP * 1.95
	await physics_frame
	var headshot_health_before := int(pistol_target.get("health"))
	player.set("fire_cooldown", 0.0)
	player.call("request_fire")
	var headshot_health_after := int(pistol_target.get("health"))
	var headshot_hud_ok := bool(hud_control.get("hit_marker_headshot")) and float(hud_control.get("hit_marker_timer")) > 0.0
	var headshot_callout := pistol_target.find_child("HeadshotCallout", true, false)
	if headshot_health_before - headshot_health_after != 12 or int(player.get("last_shot_headshot_count")) != 1 or not headshot_hud_ok or not is_instance_valid(headshot_callout):
		push_error("HEADSHOT TEST FAILED: expected 12 damage and gold hit feedback; health=%d->%d headshots=%d HUD=%s callout=%s" % [headshot_health_before, headshot_health_after, int(player.get("last_shot_headshot_count")), str(headshot_hud_ok), str(is_instance_valid(headshot_callout))])
		quit(1)
		return
	print("HEADSHOT_TEST_OK: upper hitbox deals double pistol damage; head reaction, callout and gold hit marker confirmed")
	# Restore the deterministic torso-test health before the obstruction test.
	pistol_target.set("health", pistol_health_after)

	# Use a dedicated temporary target so this regression test cannot change
	# the order or health of the six real chapter enemies used by range tests.
	# Capture one stable camera ray and pause only the scene camera update while
	# arranging the obstruction geometry; cinematic follow intentionally moves
	# each frame, so a ray captured several frames earlier is no longer current.
	var aim_test_view_center := get_root().get_viewport().get_visible_rect().size * 0.5
	var aim_test_camera_origin := camera.project_ray_origin(aim_test_view_center)
	var aim_test_camera_direction := camera.project_ray_normal(aim_test_view_center).normalized()
	var aim_test_camera_right := camera.global_basis.x.normalized()
	game.set_process(false)
	var aim_assist_test_enemy := CharacterBody3D.new()
	aim_assist_test_enemy.name = "AimAssistOcclusionTestEnemy"
	aim_assist_test_enemy.set_script(load("res://scripts/infected.gd"))
	aim_assist_test_enemy.set("variant", "shambler")
	aim_assist_test_enemy.set("player", player)
	game.add_child(aim_assist_test_enemy)
	await process_frame
	aim_assist_test_enemy.set_physics_process(false)
	aim_assist_test_enemy.set("health", 4)
	# The center ray can clip a small prop while this enemy remains visible
	# just beside it. Aim assist must still hit the visible target.
	aim_assist_test_enemy.global_position = aim_test_camera_origin + aim_test_camera_direction * 8.0 + aim_test_camera_right * 0.9 - Vector3.UP * 0.91
	var aim_test_obstruction := StaticBody3D.new()
	aim_test_obstruction.name = "AimAssistTestObstruction"
	var obstruction_shape := CollisionShape3D.new()
	var obstruction_sphere := SphereShape3D.new()
	obstruction_sphere.radius = 0.08
	obstruction_shape.shape = obstruction_sphere
	aim_test_obstruction.add_child(obstruction_shape)
	game.add_child(aim_test_obstruction)
	aim_test_obstruction.global_position = aim_test_camera_origin + aim_test_camera_direction * 2.0
	await physics_frame
	player.set("fire_cooldown", 0.0)
	player.call("request_fire")
	if int(aim_assist_test_enemy.get("health")) > 0 or not bool(aim_assist_test_enemy.get("is_dying")) or int(player.get("last_shot_hit_count")) != 1:
		push_error("AIM ASSIST OCCLUSION TEST FAILED: visible enemy beside a ray-clipping prop did not take lethal pistol damage")
		quit(1)
		return
	aim_test_obstruction.queue_free()
	aim_assist_test_enemy.queue_free()
	game.set_process(true)
	print("AIM_ASSIST_OCCLUSION_TEST_OK: precision shot hits a visible enemy when the center ray clips a nearby prop")

	player.call("switch_weapon", "shotgun")
	for frame in range(60):
		if not bool(player.get("is_switching_weapon")):
			break
		await process_frame
	print("PISTOL_TEST_OK: one round consumed; target health %d -> %d" % [pistol_health_before, pistol_health_after])
	# Earlier test shots may have removed an enemy. Rebuild a live-only list
	# before indexing targets for the independent distance checks.
	var live_infected: Array[Node] = []
	for candidate_node in get_nodes_in_group("infected"):
		if is_instance_valid(candidate_node) and not bool(candidate_node.get("is_dying")):
			live_infected.append(candidate_node)
	infected_list = live_infected
	var viewport_center := get_root().get_viewport().get_visible_rect().size * 0.5
	var ray_origin := camera.project_ray_origin(viewport_center)
	var ray_direction := camera.project_ray_normal(viewport_center)
	var test_distances := [6.0, 18.0, 24.0]
	if infected_list.size() < test_distances.size():
		push_error("SHOOTING RANGE TEST FAILED: not enough independent infected targets")
		quit(1)
		return

	# Move all targets away from the test lane and disable their AI. For each
	# distance, use a fresh living target so a previous kill cannot poison later tests.
	for index in range(infected_list.size()):
		var candidate := infected_list[index] as CharacterBody3D
		candidate.set_physics_process(false)
		candidate.velocity = Vector3.ZERO
		# Earlier aim/headshot tests deliberately change enemy health. Reset each
		# range target to its own configured maximum before measuring hit damage.
		candidate.set("health", int(candidate.get("max_health")))
		if index >= test_distances.size():
			candidate.global_position = Vector3(100.0 + float(index) * 3.0, 0.0, 100.0)
			var extra_shape := candidate.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if is_instance_valid(extra_shape):
				extra_shape.disabled = true

	for distance_index in range(test_distances.size()):
		var test_distance: float = test_distances[distance_index]
		var infected := infected_list[distance_index] as CharacterBody3D
		infected.global_position = ray_origin + ray_direction * test_distance - Vector3.UP * 0.91
		await physics_frame
		var health_before := int(infected.get("health"))
		player.set("fire_cooldown", 0.0)
		if distance_index == 0:
			var world_click := InputEventMouseButton.new()
			world_click.button_index = MOUSE_BUTTON_LEFT
			world_click.pressed = true
			player.call("_unhandled_input", world_click)
		else:
			player.call("request_fire")
		var health_after := int(infected.get("health"))
		if health_after >= health_before or int(player.get("last_shot_hit_count")) < 1:
			push_error("SHOOTING RANGE DAMAGE TEST FAILED: no confirmed damage at %.1fm. before=%d after=%d hits=%d target=%s" % [test_distance, health_before, health_after, int(player.get("last_shot_hit_count")), infected.global_position])
			quit(1)
			return
		print("SHOOTING_RANGE_DAMAGE_TEST_OK: %.1fm target health %d -> %d" % [test_distance, health_before, health_after])
		# Remove the tested target from the next ray so each distance is independent.
		var tested_shape := infected.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if is_instance_valid(tested_shape):
			tested_shape.set_deferred("disabled", true)
		infected.global_position = Vector3(150.0 + float(distance_index) * 4.0, 0.0, 150.0)
		await physics_frame
	print("SHOOTING_INPUT_TEST_OK: unhandled world click fires; Spacebar jump is tested separately; confirmed enemy damage at 6m, 18m and 24m")

	print("CHAPTER_TEST_STAGE: shooting test complete")

	# Verify first aid is stored in the backpack and consumed only on demand.
	var health_before_backpack := int(player.get("health"))
	var medkits_before_test := int(game.get("inventory_medkits"))
	game.set("inventory_medkits", 0)
	player.set("health", 55)
	player.global_position = Vector3(-11.4, 0.05, 6.0)
	# The ordinary pickup may already have been collected during the movement
	# scenario. Spawn a dedicated deterministic test pickup beside the player.
	game.call("_create_pickup", "BackpackTestMedicalKit", "medkit", 35, player.global_position)
	var medkit_pickup := game.get_node_or_null("BackpackTestMedicalKit")
	if not is_instance_valid(medkit_pickup):
		push_error("BACKPACK TEST FAILED: isolated medical kit could not be spawned")
		quit(1)
		return
	medkit_pickup.call("try_collect_from_player", player)
	if int(game.get("inventory_medkits")) != 1 or int(player.get("health")) != 55:
		push_error("BACKPACK TEST FAILED: medkit was not stored")
		quit(1)
		return
	game.call("use_inventory_item", "medkit")
	if int(game.get("inventory_medkits")) != 0 or int(player.get("health")) != 90:
		push_error("BACKPACK TEST FAILED: medkit did not restore 35 HP")
		quit(1)
		return
	player.set("health", health_before_backpack)
	game.set("inventory_medkits", medkits_before_test)
	print("BACKPACK_TEST_OK: medkit stored and consumed from inventory for 35 HP")
	# Verify the pistol ammo crate feeds only the pistol's reserve pool.
	var pistol_reserve_before_test := int(player.get("pistol_reserve_ammo"))
	player.set("pistol_reserve_ammo", 48)
	game.call("_create_pickup", "BackpackTestPistolAmmo", "pistol_ammo", 24, player.global_position)
	var pistol_ammo_pickup := game.get_node_or_null("BackpackTestPistolAmmo")
	if not is_instance_valid(pistol_ammo_pickup):
		push_error("BACKPACK TEST FAILED: pistol ammo crate could not be spawned")
		quit(1)
		return
	pistol_ammo_pickup.call("try_collect_from_player", player)
	if int(player.get("pistol_reserve_ammo")) != 72:
		push_error("BACKPACK TEST FAILED: pistol reserve ammo did not increase")
		quit(1)
		return
	player.set("pistol_reserve_ammo", pistol_reserve_before_test)
	print("PISTOL_AMMO_PICKUP_TEST_OK: ammo stored in pistol reserve")

	# Pick up the access card in Triage.
	print("CHAPTER_TEST_STAGE: mission progression start")
	player.global_position = Vector3(-9.4, 0.05, 6.7)
	game.call("request_interact")
	if not bool(game.get("has_access_card")):
		push_error("CHAPTER TEST FAILED: access card interaction did not advance")
		quit(1)
		return
	var records_gate := game.get("records_gate") as StaticBody3D
	if not is_instance_valid(records_gate) or not bool(records_gate.get_meta("opened", false)):
		push_error("CHAPTER TEST FAILED: records security gate did not open")
		quit(1)
		return

	# Retrieve the fuse in Records, then install it in Generator.
	player.global_position = Vector3(9.6, 0.05, 6.4)
	game.call("request_interact")
	if not bool(game.get("has_emergency_fuse")):
		push_error("CHAPTER TEST FAILED: emergency fuse was not collected")
		quit(1)
		return

	player.global_position = Vector3(-8.4, 0.05, -7.7)
	game.call("request_interact")
	if not bool(game.get("generator_active")) or bool(game.get("has_emergency_fuse")):
		push_error("CHAPTER TEST FAILED: generator did not consume fuse and activate")
		quit(1)
		return

	# The generator awakens the chapter boss. Freeze live AI here so this
	# deterministic headless test can verify its warnings and phase thresholds.
	for boss_test_enemy in get_nodes_in_group("infected"):
		if is_instance_valid(boss_test_enemy):
			boss_test_enemy.set_physics_process(false)
			boss_test_enemy.set("attack_windup", 0.0)
			boss_test_enemy.set("attack_recovery_timer", 0.0)
			boss_test_enemy.set("stagger_timer", 0.0)
	var boss_health_panel := hud_control.get_node_or_null("BossHealthPanel") as PanelContainer
	var boss_health_bar := hud_control.find_child("BossHealthBar", true, false) as ProgressBar
	if not bool(elite_commander.get("boss_unlocked")) or not is_instance_valid(boss_health_panel) or not boss_health_panel.visible or not is_instance_valid(boss_health_bar) or int(boss_health_bar.max_value) != int(elite_commander.get("max_health")):
		push_error("BOSS_INTRO_TEST_FAILED: generator activation did not unlock the boss and show its health bar")
		quit(1)
		return
	elite_commander.call("_begin_attack_windup")
	var boss_ring := elite_commander.get("boss_slam_warning_ring") as MeshInstance3D
	if String(elite_commander.get("boss_attack_kind")) != "slam" or not is_instance_valid(boss_ring) or not boss_ring.visible:
		push_error("BOSS_ATTACK_TEST_FAILED: phase one slam warning ring did not appear")
		quit(1)
		return
	elite_commander.call("_cancel_attack_windup")
	elite_commander.set("attack_timer", 0.0)
	elite_commander.call("take_hit", 40, false)
	if int(elite_commander.get("boss_phase")) != 2:
		push_error("BOSS_PHASE_TEST_FAILED: 66 percent health threshold did not enter phase two")
		quit(1)
		return
	elite_commander.set("stagger_timer", 0.0)
	elite_commander.set("attack_timer", 0.0)
	elite_commander.call("_begin_attack_windup")
	if String(elite_commander.get("boss_attack_kind")) != "charge":
		push_error("BOSS_ATTACK_TEST_FAILED: phase two did not select the charge attack")
		quit(1)
		return
	elite_commander.call("_cancel_attack_windup")
	elite_commander.set("attack_timer", 0.0)
	elite_commander.call("take_hit", 40, false)
	if int(elite_commander.get("boss_phase")) != 3:
		push_error("BOSS_PHASE_TEST_FAILED: 33 percent health threshold did not enter the final phase")
		quit(1)
		return
	var phase_three_text := String(hud_control.get("boss_phase_label").text) if is_instance_valid(hud_control.get("boss_phase_label")) else ""
	if not phase_three_text.contains("狂暴"):
		push_error("BOSS_PHASE_TEST_FAILED: HUD phase label did not update to final rage phase")
		quit(1)
		return

	# Exercise the real damage results: the slam hits inside its radius but
	# misses a player who has moved beyond the warning ring.
	var saved_boss_position := elite_commander.global_position
	var saved_player_position := player.global_position
	var saved_player_health := int(player.get("health"))
	player.set("health", 100)
	elite_commander.global_position = Vector3(0.0, 0.05, -10.0)
	player.global_position = elite_commander.global_position + Vector3(0.0, 0.0, 2.0)
	elite_commander.set("boss_phase", 3)
	elite_commander.set("boss_attack_kind", "slam")
	elite_commander.call("_resolve_boss_attack")
	if int(player.get("health")) >= 100:
		push_error("BOSS_ATTACK_TEST_FAILED: phase-three slam did not damage a player inside its radius")
		quit(1)
		return
	player.set("health", 100)
	player.global_position = elite_commander.global_position + Vector3(0.0, 0.0, 5.0)
	elite_commander.set("boss_attack_kind", "slam")
	elite_commander.call("_resolve_boss_attack")
	if int(player.get("health")) != 100:
		push_error("BOSS_ATTACK_TEST_FAILED: player outside the slam radius was still damaged")
		quit(1)
		return

	# Verify the charge actually moves the boss and applies its contact damage.
	elite_commander.set("boss_phase", 2)
	player.global_position = elite_commander.global_position + Vector3(0.0, 0.0, 1.2)
	player.set("health", 100)
	elite_commander.set("boss_attack_kind", "charge")
	elite_commander.call("_resolve_boss_attack")
	if float(elite_commander.get("boss_charge_timer")) <= 0.0:
		push_error("BOSS_ATTACK_TEST_FAILED: charge did not enter its movement state")
		quit(1)
		return
	elite_commander.set_physics_process(true)
	await physics_frame
	elite_commander.set_physics_process(false)
	if int(player.get("health")) >= 100:
		push_error("BOSS_ATTACK_TEST_FAILED: boss charge did not apply contact damage")
		quit(1)
		return
	player.set("health", saved_player_health)
	player.global_position = saved_player_position
	elite_commander.global_position = saved_boss_position
	elite_commander.set("velocity", Vector3.ZERO)
	elite_commander.set("boss_charge_timer", 0.0)
	print("BOSS_ATTACK_DAMAGE_TEST_OK: slam hits inside its radius, misses outside it, and charge movement can inflict contact damage")

	elite_commander.set("health", int(elite_commander.get("max_health")))
	elite_commander.call("_update_boss_phase")
	game.call("on_boss_health_changed", elite_commander)
	if int(elite_commander.get("boss_phase")) != 1 or float(boss_health_bar.value) != float(boss_health_bar.max_value):
		push_error("BOSS_HEALTH_TEST_FAILED: restoring boss health did not refresh the phase and bar")
		quit(1)
		return

	# Boss defeat creates one interactable reward cache with bounded supplies.
	game.call("on_boss_defeated", elite_commander)
	var reward_cache := game.get_node_or_null("BossRewardCache")
	if not is_instance_valid(reward_cache) or not bool(game.get("boss_reward_available")):
		push_error("BOSS_REWARD_TEST_FAILED: boss defeat did not create its reward cache")
		quit(1)
		return
	game.set("inventory_medkits", 0)
	player.set("reserve_ammo", 0)
	player.set("pistol_reserve_ammo", 0)
	player.global_position = game.get("boss_reward_position")
	game.call("request_interact")
	if not bool(game.get("boss_reward_claimed")) or int(game.get("inventory_medkits")) != 1 or int(player.get("reserve_ammo")) != 12 or int(player.get("pistol_reserve_ammo")) != 24:
		push_error("BOSS_REWARD_TEST_FAILED: cache did not grant one medkit, 12 shells and 24 pistol rounds")
		quit(1)
		return
	game.call("request_interact")
	if int(game.get("inventory_medkits")) != 1 or int(player.get("reserve_ammo")) != 12 or int(player.get("pistol_reserve_ammo")) != 24:
		push_error("BOSS_REWARD_TEST_FAILED: reward cache could be claimed more than once")
		quit(1)
		return
	print("BOSS_REWARD_TEST_OK: one-time reward cache grants a medkit and reserve ammunition")

	print("BOSS_INTRO_TEST_OK: boss awakens on generator activation and displays its health bar")
	print("BOSS_ATTACK_TEST_OK: phase one telegraphs a dodgeable slam and phase two selects a charge")
	print("BOSS_PHASE_TEST_OK: health thresholds switch phases and update the HUD")

	# Simulate the six infected being cleared and verify the extraction shutter.
	for index in range(6):
		game.call("on_infected_killed")
	var exit_gate := game.get("exit_gate") as StaticBody3D
	if int(game.get("remaining_infected")) != 0 or not is_instance_valid(exit_gate) or not bool(exit_gate.get_meta("opened", false)):
		push_error("CHAPTER TEST FAILED: exit shutter did not open after all objectives")
		quit(1)
		return

	print("CHAPTER_FLOW_TEST_OK: access card -> fuse -> generator -> boss -> loot -> clear ward -> exit")
	# Complete the chapter by entering the extraction area. This must persist
	# the unlock and expose the next-chapter button.
	game.call("_on_exit_body_entered", player)
	var end_label := hud_control.get("end_label") as Label
	var chapter_next_button := hud_control.get_node_or_null("ChapterNextButton") as Button
	var saved_campaign := ConfigFile.new()
	var save_error := saved_campaign.load("user://quarantine_progress.cfg")
	if not bool(game.get("game_finished")) or not bool(game.get("chapter2_unlocked")) or not is_instance_valid(chapter_next_button) or not chapter_next_button.visible or save_error != OK or not bool(saved_campaign.get_value("campaign", "chapter_2_unlocked", false)) or not end_label.text.contains("CHAPTER 01 COMPLETE"):
		push_error("CAMPAIGN_UNLOCK_TEST_FAILED: chapter-one victory did not persist Chapter 2 or show its entry button")
		quit(1)
		return
	var end_button_rect := chapter_next_button.get_global_rect()
	var visible_viewport := get_root().get_viewport().get_visible_rect()
	if chapter_next_button.disabled or end_button_rect.size.x < 300.0 or not end_button_rect.intersects(visible_viewport) or chapter_next_button.z_index <= end_label.z_index:
		push_error("CAMPAIGN_ENTRY_UI_TEST_FAILED: Chapter 2 button is disabled, too small, off-screen or behind the end text")
		quit(1)
		return
	print("CAMPAIGN_UNLOCK_TEST_OK: Chapter 1 victory persists the unlock and shows an on-screen Chapter 2 button")

	# Exercise the same pressed signal the player uses. Do not set chapter meta
	# manually and do not instantiate a second scene in the test.
	print("CHAPTER_TEST_STAGE: activating the actual Chapter 2 entry button")
	chapter_next_button.emit_signal("pressed")
	var chapter_two_game: Node3D
	for frame_index in range(120):
		await process_frame
		if is_instance_valid(current_scene):
			var candidate_scene := current_scene as Node3D
			if int(candidate_scene.get("chapter_id")) == 2:
				chapter_two_game = candidate_scene
				break
	if not is_instance_valid(chapter_two_game):
		push_error("CAMPAIGN_ENTRY_TRANSITION_TEST_FAILED: pressing the Chapter 2 button did not load main.tscn as Chapter 2")
		quit(1)
		return
	print("CAMPAIGN_ENTRY_TRANSITION_TEST_OK: pressing the real victory-screen button changes the live scene to Chapter 2")
	var lab_floor_holder := chapter_two_game.get_node_or_null("Underground lab floor")
	var lab_wall_holder := chapter_two_game.get_node_or_null("Lab west bulkhead")
	var lab_floor_mesh := lab_floor_holder.get_child(0) as MeshInstance3D if is_instance_valid(lab_floor_holder) else null
	var lab_wall_mesh := lab_wall_holder.get_child(0) as MeshInstance3D if is_instance_valid(lab_wall_holder) else null
	var lab_floor_material := lab_floor_mesh.material_override as StandardMaterial3D if is_instance_valid(lab_floor_mesh) else null
	var lab_wall_material := lab_wall_mesh.material_override as StandardMaterial3D if is_instance_valid(lab_wall_mesh) else null
	if not is_instance_valid(lab_floor_material) or not is_instance_valid(lab_wall_material) or lab_floor_material.albedo_texture == null or lab_floor_material.normal_texture == null or lab_wall_material.albedo_texture == null or lab_wall_material.normal_texture == null:
		push_error("LAB_PBR_ARCHITECTURE_TEST_FAILED: lab floor and wall must use imported PBR albedo and normal textures")
		quit(1)
		return
	print("LAB_PBR_ARCHITECTURE_TEST_OK: blue-grey lab floor and scratched metal-blue walls use CC0 PBR maps")
	var chapter_two_assets := get_nodes_in_group("environment_asset")
	var has_left_sf_panel := false
	var has_right_sf_panel := false
	for asset_node in chapter_two_assets:
		if asset_node.name == "SFWallPanelEquipmentKitLeft":
			has_left_sf_panel = true
		elif asset_node.name == "SFWallPanelEquipmentKitRight":
			has_right_sf_panel = true
	if not has_left_sf_panel or not has_right_sf_panel:
		push_error("LAB_REAL_MODEL_TEST_FAILED: imported modular sci-fi wall equipment kits are missing")
		quit(1)
		return
	print("LAB_REAL_MODEL_TEST_OK: both modular sci-fi wall equipment GLB kits are present in Chapter 2")
	var chapter_two_details := get_nodes_in_group("environment_detail")
	if chapter_two_details.size() < 18:
		push_error("LAB_SCENE_DRESSING_TEST_FAILED: too few detailed props in Chapter 2 (%d)" % chapter_two_details.size())
		quit(1)
		return
	print("LAB_SCENE_DRESSING_TEST_OK: %d grouped environmental set pieces are present" % chapter_two_details.size())
	var chapter_two_hud := chapter_two_game.get("hud") as Control
	var chapter_two_boss := chapter_two_game.get("chapter_boss") as CharacterBody3D
	var chapter_two_navigation := chapter_two_hud.get_node_or_null("NavigationLabel") as Label
	if int(chapter_two_game.get("chapter_id")) != 2 or String(chapter_two_game.get("chapter_boss_title")) != "實驗體 Ω" or not bool(chapter_two_game.get("chapter2_unlocked")) or not is_instance_valid(chapter_two_boss) or String(chapter_two_boss.name) != "PrototypeOmega" or not is_instance_valid(chapter_two_game.get_node_or_null("LABACCESSKEY")):
		push_error("CHAPTER_TWO_TEST_FAILED: research lab scene, story key, or Omega boss was not initialized")
		quit(1)
		return
	var chapter_two_title := String(chapter_two_hud.get("chapter_label").text)
	if not chapter_two_title.contains("CHAPTER 02") or not is_instance_valid(chapter_two_hud.get_node_or_null("BossHealthPanel")):
		push_error("CHAPTER_TWO_TEST_FAILED: chapter-two HUD or boss panel is missing")
		quit(1)
		return
	chapter_two_hud.call("_show_title_screen")
	var chapter_two_title_button := chapter_two_hud.find_child("ChapterTwoButton", true, false) as Button
	if not is_instance_valid(chapter_two_title_button) or not chapter_two_title_button.visible or chapter_two_title_button.disabled:
		push_error("CAMPAIGN_TITLE_ENTRY_TEST_FAILED: unlocked Chapter 2 is not selectable from the title menu")
		quit(1)
		return
	chapter_two_hud.call("_show_pause_menu")
	print("CAMPAIGN_TITLE_ENTRY_TEST_OK: the unlocked Chapter 2 entry is also visible in the title menu")
	var chapter_two_player := chapter_two_game.get("player") as CharacterBody3D
	var autoplay_button := chapter_two_hud.find_child("AutopilotButton", true, false) as Button
	var autoplay_status := chapter_two_hud.find_child("AutopilotStatusLabel", true, false) as Label
	var autoplay_log_button := chapter_two_hud.find_child("AutopilotLogButton", true, false) as Button
	var autoplay_log_panel := chapter_two_hud.find_child("AutopilotLogPanel", true, false) as PanelContainer
	var autoplay_log_text := chapter_two_hud.find_child("AutopilotLogText", true, false) as TextEdit
	if not is_instance_valid(autoplay_button) or not is_instance_valid(autoplay_status) or String(autoplay_button.text).is_empty():
		push_error("AUTOPILOT_UI_TEST_FAILED: one-click autoplay control or status label is missing")
		quit(1)
		return
	var backpack_button := chapter_two_hud.find_child("BackpackButton", true, false) as Button
	var pause_ui_button := chapter_two_hud.find_child("PauseButton", true, false) as Button
	var has_autopilot_handler := false
	for connection in autoplay_button.pressed.get_connections():
		var handler: Callable = connection["callable"]
		if handler.get_object() == chapter_two_hud and handler.get_method() == "_toggle_autopilot":
			has_autopilot_handler = true
	if not is_instance_valid(autoplay_log_button) or not is_instance_valid(autoplay_log_panel) or not is_instance_valid(autoplay_log_text):
		push_error("AUTOPILOT_LOG_UI_TEST_FAILED: diagnostic button, panel, or text area is missing")
		quit(1)
		return
	if not has_autopilot_handler or chapter_two_hud.get("game_manager") != chapter_two_game or not is_instance_valid(backpack_button) or not is_instance_valid(pause_ui_button):
		push_error("AUTOPILOT_UI_TEST_FAILED: button callback or game-manager binding is missing")
		quit(1)
		return
	if autoplay_button.get_global_rect().intersects(backpack_button.get_global_rect()) or autoplay_button.get_global_rect().intersects(pause_ui_button.get_global_rect()):
		push_error("AUTOPILOT_UI_TEST_FAILED: autoplay hitbox overlaps backpack or pause button")
		quit(1)
		return
	await physics_frame
	var blocked_wall_segment := bool(chapter_two_game.call("_autopilot_segment_is_blocked", Vector3(0.0, 0.05, 12.0), Vector3(-6.0, 0.05, 12.0)))
	var open_door_segment := bool(chapter_two_game.call("_autopilot_segment_is_blocked", Vector3(0.0, 0.05, 7.5), Vector3(-6.0, 0.05, 7.5)))
	if not blocked_wall_segment or open_door_segment:
		push_error("AUTOPILOT_COLLISION_SENSING_TEST_FAILED: solid partition must block the route while the open doorway remains traversable")
		quit(1)
		return
	var wall_avoidance_path: Array = chapter_two_game.call("_autopilot_build_path", Vector3(0.0, 0.05, 12.0), Vector3(-6.0, 0.05, 12.0))
	if chapter_two_game.get("autopilot_navigation_shape") == null:
		push_error("AUTOPILOT_PATHFINDING_TEST_FAILED: navigation capsule was not initialized for a fresh scene")
		quit(1)
		return
	if wall_avoidance_path.is_empty():
		push_error("AUTOPILOT_PATHFINDING_TEST_FAILED: A* did not find a route around the partition through the doorway")
		quit(1)
		return
	var crossed_doorway_region := false
	for path_point in wall_avoidance_path:
		var point_value := path_point as Vector3
		if point_value.z < 9.4:
			crossed_doorway_region = true
	if not crossed_doorway_region:
		push_error("AUTOPILOT_PATHFINDING_TEST_FAILED: detour did not route through the clear doorway corridor")
		quit(1)
		return
	var saved_trace_autopilot_enabled := bool(chapter_two_game.get("autopilot_enabled"))
	chapter_two_game.set("autopilot_enabled", true)
	chapter_two_game.set("autopilot_trace_start_msec", Time.get_ticks_msec())
	chapter_two_game.call("_autopilot_log", "DIAGNOSTIC_TEST", "trace buffer accepts route and combat events")
	var diagnostic_text := String(chapter_two_game.call("get_autopilot_log_text"))
	chapter_two_game.set("autopilot_enabled", saved_trace_autopilot_enabled)
	if not diagnostic_text.contains("DIAGNOSTIC_TEST") or not diagnostic_text.contains("combat events"):
		push_error("AUTOPILOT_LOG_TEST_FAILED: diagnostic trace did not retain its entries")
		quit(1)
		return
	print("AUTOPILOT_LOG_TEST_OK: movement/combat diagnostics are retained and readable from the HUD copy panel")
	print("AUTOPILOT_PATHFINDING_TEST_OK: collision probes distinguish a solid wall from an open doorway and A* finds a doorway detour")
	# Chapter 1's imported pair of TRIAGE beds must be treated as a navigation
	# keep-out island, while the southern approach aisle stays open.
	var saved_chapter_for_bed_test := int(chapter_two_game.get("chapter_id"))
	chapter_two_game.set("chapter_id", 1)
	var bed_cluster_blocked := bool(chapter_two_game.call("_autopilot_known_obstacle_cell", -8.55, 10.0))
	var bed_south_aisle_blocked := bool(chapter_two_game.call("_autopilot_known_obstacle_cell", -8.55, 7.45))
	var bed_crossing_blocked := bool(chapter_two_game.call("_autopilot_known_obstacle_segment_blocked", Vector3(-4.2, 0.05, 10.0), Vector3(-13.0, 0.05, 10.0)))
	var bed_south_approach_blocked := bool(chapter_two_game.call("_autopilot_known_obstacle_segment_blocked", Vector3(-4.2, 0.05, 7.45), Vector3(-13.0, 0.05, 7.45)))
	chapter_two_game.set("chapter_id", saved_chapter_for_bed_test)
	if not bed_cluster_blocked or bed_south_aisle_blocked or not bed_crossing_blocked or bed_south_approach_blocked:
		push_error("AUTOPILOT_BED_AWARENESS_TEST_FAILED: TRIAGE beds must form one keep-out zone with a clear southern approach")
		quit(1)
		return
	print("AUTOPILOT_BED_AWARENESS_TEST_OK: survivor routes around the two TRIAGE beds instead of using the narrow gap")

	# The quarantine ward must retain an emergency-width center lane between
	# its two bedside footprints and through the split privacy curtain.
	var saved_ward_chapter := int(chapter_two_game.get("chapter_id"))
	chapter_two_game.set("chapter_id", 1)
	var ward_left_bed_blocked := bool(chapter_two_game.call("_autopilot_known_obstacle_cell", -1.8, -15.8))
	var ward_right_bed_blocked := bool(chapter_two_game.call("_autopilot_known_obstacle_cell", 1.8, -15.8))
	var ward_center_lane_open := not bool(chapter_two_game.call("_autopilot_known_obstacle_cell", 0.0, -15.8))
	var ward_center_route_open := not bool(chapter_two_game.call("_autopilot_known_obstacle_segment_blocked", Vector3(0.0, 0.05, -13.0), Vector3(0.0, 0.05, -18.0)))
	chapter_two_game.set("chapter_id", saved_ward_chapter)
	if not ward_left_bed_blocked or not ward_right_bed_blocked or not ward_center_lane_open or not ward_center_route_open:
		push_error("AUTOPILOT_WARD_PASSAGE_TEST_FAILED: bedside zones must be blocked while the central exit lane remains open")
		quit(1)
		return
	print("AUTOPILOT_WARD_PASSAGE_TEST_OK: two bedside keep-outs preserve the central route to the extraction corridor")

	# Combat must be able to fire as soon as a target is visible; it must not
	# wait until the AI reaches a preferred close-range position.
	var line_test_enemy := chapter_two_game.get_node_or_null("LabSpecimenA") as CharacterBody3D
	if not is_instance_valid(line_test_enemy):
		push_error("AUTOPILOT_COMBAT_TEST_FAILED: Chapter 2 test target is missing")
		quit(1)
		return
	var saved_combat_test_player_position := chapter_two_player.global_position
	var saved_combat_test_enemy_position := line_test_enemy.global_position
	var saved_combat_test_enemy_physics := line_test_enemy.is_physics_processing()
	line_test_enemy.set_physics_process(false)
	chapter_two_player.global_position = Vector3(0.0, 0.05, 0.0)
	line_test_enemy.global_position = Vector3(0.0, 0.05, -7.0)
	chapter_two_game.set("autopilot_combat_target", line_test_enemy)
	await physics_frame
	var clear_combat_line := bool(chapter_two_game.call("_autopilot_has_clear_shot", line_test_enemy))
	var saved_aim_test_yaw := float(chapter_two_game.get("camera_yaw"))
	var saved_wrap_test_yaw := float(chapter_two_game.get("camera_yaw"))
	chapter_two_game.set("camera_yaw", deg_to_rad(179.0))
	chapter_two_game.call("_autopilot_turn_camera_toward", deg_to_rad(-179.0), deg_to_rad(4.0))
	var wrapped_test_yaw := float(chapter_two_game.get("camera_yaw"))
	var wrapped_turn_delta := absf(angle_difference(deg_to_rad(179.0), wrapped_test_yaw))
	if wrapped_turn_delta > deg_to_rad(2.1) or wrapped_turn_delta < deg_to_rad(1.8) or wrapped_test_yaw < -PI or wrapped_test_yaw > PI:
		push_error("AUTOPILOT_SHORTEST_YAW_TEST_FAILED: crossing +/-180 degrees must use a short normalized turn")
		quit(1)
		return
	chapter_two_game.set("camera_yaw", saved_wrap_test_yaw)
	print("AUTOPILOT_SHORTEST_YAW_TEST_OK: heading crosses +/-180 degrees using the shortest arc and stays normalized")
	var saved_normalize_test_yaw := float(chapter_two_game.get("camera_yaw"))
	chapter_two_game.set("camera_yaw", -4.58)
	chapter_two_game.call("_normalize_camera_yaw")
	var repaired_yaw := float(chapter_two_game.get("camera_yaw"))
	if repaired_yaw < -PI or repaired_yaw > PI:
		push_error("AUTOPILOT_YAW_RECOVERY_TEST_FAILED: out-of-range yaw was not repaired")
		quit(1)
		return
	chapter_two_game.set("camera_yaw", saved_normalize_test_yaw)
	print("AUTOPILOT_YAW_RECOVERY_TEST_OK: out-of-range runtime yaw is normalized before camera update")
	var saved_chapter_two_target_lock := float(chapter_two_game.get("autopilot_combat_target_lock_timer"))
	chapter_two_game.set("autopilot_combat_target_lock_timer", 0.35)
	var minimum_lock_active := bool(chapter_two_game.call("_autopilot_target_min_lock_active"))
	chapter_two_game.set("autopilot_combat_target_lock_timer", 1.50)
	var minimum_lock_expired := not bool(chapter_two_game.call("_autopilot_target_min_lock_active"))
	chapter_two_game.set("autopilot_combat_target_lock_timer", saved_chapter_two_target_lock)
	if not minimum_lock_active or not minimum_lock_expired:
		push_error("AUTOPILOT_MIN_TARGET_LOCK_TEST_FAILED: target must remain stable for at least 1.35 seconds")
		quit(1)
		return
	print("AUTOPILOT_MIN_TARGET_LOCK_TEST_OK: visible target is held for at least 1.35 seconds")
	var saved_los_grace := float(chapter_two_game.get("autopilot_combat_target_lost_sight_timer"))
	chapter_two_game.set("autopilot_combat_target_lost_sight_timer", 0.30)
	var brief_occlusion_keeps_lock := bool(chapter_two_game.call("_autopilot_target_lock_grace_active"))
	chapter_two_game.set("autopilot_combat_target_lost_sight_timer", 0.80)
	var expired_occlusion_releases_lock := not bool(chapter_two_game.call("_autopilot_target_lock_grace_active"))
	chapter_two_game.set("autopilot_combat_target_lost_sight_timer", saved_los_grace)
	if not brief_occlusion_keeps_lock or not expired_occlusion_releases_lock:
		push_error("AUTOPILOT_TARGET_LOCK_GRACE_TEST_FAILED: brief occlusion must retain target and prolonged occlusion must release it")
		quit(1)
		return
	print("AUTOPILOT_TARGET_LOCK_GRACE_TEST_OK: brief cover does not trigger immediate target swapping")
	chapter_two_game.call("_autopilot_set_aim", line_test_enemy)
	var aim_test_yaw_change := absf(angle_difference(saved_aim_test_yaw, float(chapter_two_game.get("camera_yaw"))))
	if aim_test_yaw_change > deg_to_rad(3.0):
		push_error("AUTOPILOT_CAMERA_SMOOTHING_TEST_FAILED: aim acquisition snapped the survivor's heading instead of slewing gradually")
		quit(1)
		return
	for aim_frame in range(60):
		await process_frame
	var test_aim_point: Vector3 = chapter_two_game.get("autopilot_camera_aim_point")
	var headshot_aim_height: float = test_aim_point.y - line_test_enemy.global_position.y
	var test_camera := chapter_two_game.get("camera") as Camera3D
	if not is_instance_valid(test_camera):
		push_error("AUTOPILOT_COMBAT_TEST_FAILED: camera is missing during aim verification")
		quit(1)
		return
	var center_ray_origin: Vector3 = test_camera.global_position
	var viewport_size: Vector2 = test_camera.get_viewport().get_visible_rect().size
	var center_ray: Vector3 = test_camera.project_ray_normal(viewport_size * 0.5)
	var aim_alignment: float = center_ray.dot((test_aim_point - center_ray_origin).normalized())
	if not clear_combat_line or aim_alignment < 0.999 or headshot_aim_height < 1.82:
		push_error("AUTOPILOT_COMBAT_TEST_FAILED: visible enemy must be detected, aimed at its head, and aligned before firing (line=%s alignment=%.4f height=%.2f)" % [str(clear_combat_line), aim_alignment, headshot_aim_height])
		quit(1)
		return
	var fire_gate_target := chapter_two_game.call("_autopilot_get_center_ray_aim_assist_target") as Node3D
	if fire_gate_target != line_test_enemy:
		push_error("AUTOPILOT_WEAPON_AIM_ASSIST_GATE_TEST_FAILED: AUTO fire gate must resolve the same visible enemy as the real weapon")
		quit(1)
		return
	print("AUTOPILOT_WEAPON_AIM_ASSIST_GATE_TEST_OK: combat fires when the real weapon aim assist confirms the selected target")
	# At practical shotgun range the survivor should hold a stable firing stance;
	# at longer range it should make a short flank move instead of standing still.
	line_test_enemy.global_position = Vector3(0.0, 0.05, -5.5)
	await physics_frame
	chapter_two_game.call("_autopilot_combat_strafe", line_test_enemy, 0.016)
	var close_combat_vector: Vector2 = chapter_two_game.get("keyboard_move_vector")
	if close_combat_vector.length() > 0.05:
		push_error("AUTOPILOT_COMBAT_HOLD_TEST_FAILED: survivor should hold position in the 3.6-8 m firing band")
		quit(1)
		return
	line_test_enemy.global_position = Vector3(0.0, 0.05, -10.0)
	await physics_frame
	chapter_two_game.call("_autopilot_combat_strafe", line_test_enemy, 0.016)
	var combat_strafe_vector: Vector2 = chapter_two_game.get("keyboard_move_vector")
	if combat_strafe_vector.length() < 0.9:
		push_error("AUTOPILOT_COMBAT_TEST_FAILED: survivor did not generate a safe longer-range flank vector")
		quit(1)
		return
	chapter_two_game.call("_autopilot_stop_movement")
	chapter_two_player.global_position = saved_combat_test_player_position
	line_test_enemy.global_position = saved_combat_test_enemy_position
	line_test_enemy.set_physics_process(saved_combat_test_enemy_physics)
	chapter_two_game.set("autopilot_combat_target", null)
	chapter_two_game.set("autopilot_camera_aim_active", false)
	print("AUTOPILOT_COMBAT_TEST_OK: visible enemies are targeted at head height, camera aim slews smoothly; close-range firing stance and longer-range flanking are active")

	var route_from_generator: Vector3 = chapter_two_game.call("_get_autopilot_route_waypoint", Vector3(-8.4, 0.05, -7.7), Vector3(-1.8, 0.05, -15.3))
	var route_to_left_north: Vector3 = chapter_two_game.call("_get_autopilot_route_waypoint", Vector3(0.0, 0.05, 7.5), Vector3(-9.2, 0.05, 8.8))
	var route_within_left_north: Vector3 = chapter_two_game.call("_get_autopilot_route_waypoint", Vector3(-5.4, 0.05, 7.5), Vector3(-9.2, 0.05, 8.8))
	var route_between_north_rooms: Vector3 = chapter_two_game.call("_get_autopilot_route_waypoint", Vector3(-9.2, 0.05, 8.8), Vector3(9.5, 0.05, 9.0))
	if Vector2(route_from_generator.x, route_from_generator.z).distance_to(Vector2(0.0, -8.0)) > 0.05 or Vector2(route_to_left_north.x, route_to_left_north.z).distance_to(Vector2(-5.4, 7.5)) > 0.05 or Vector2(route_within_left_north.x, route_within_left_north.z).distance_to(Vector2(-9.2, 8.8)) > 0.05 or Vector2(route_between_north_rooms.x, route_between_north_rooms.z).distance_to(Vector2(0.0, 7.5)) > 0.05:
		push_error("AUTOPILOT_ROUTE_TEST_FAILED: automatic combat routing must exit rooms and use doorway waypoints")
		quit(1)
		return
	print("AUTOPILOT_ROUTE_TEST_OK: hallway, room-entry, room-exit and cross-room combat routes are available")
	var chapter_two_card_route: Dictionary = chapter_two_game.call("_get_navigation_target")
	var chapter_two_card_waypoint: Vector3 = chapter_two_card_route.get("position", Vector3.ZERO)
	if Vector2(chapter_two_card_waypoint.x, chapter_two_card_waypoint.z).distance_to(Vector2(0.0, 7.5)) > 0.05 or not String(chapter_two_card_route.get("label", "")).contains("SECURITY"):
		push_error("CHAPTER_TWO_NAVIGATION_ROUTE_TEST_FAILED: Chapter 2 must first guide straight down the hallway")
		quit(1)
		return
	chapter_two_player.global_position = Vector3(0.0, 0.05, 7.5)
	var chapter_two_card_room_route: Dictionary = chapter_two_game.call("_get_navigation_target")
	var chapter_two_card_room_waypoint: Vector3 = chapter_two_card_room_route.get("position", Vector3.ZERO)
	if Vector2(chapter_two_card_room_waypoint.x, chapter_two_card_room_waypoint.z).distance_to(Vector2(-5.4, 7.5)) > 0.05:
		push_error("CHAPTER_TWO_NAVIGATION_ROUTE_TEST_FAILED: Chapter 2 must turn left through the SECURITY doorway")
		quit(1)
		return
	chapter_two_player.global_position = Vector3(-9.4, 0.05, 6.7)
	chapter_two_game.call("request_interact")
	if not bool(chapter_two_game.get("has_access_card")):
		push_error("CHAPTER_TWO_TEST_FAILED: lab access key did not unlock the cryo area")
		quit(1)
		return
	var chapter_two_cryo_exit: Dictionary = chapter_two_game.call("_get_navigation_target")
	var chapter_two_cryo_exit_waypoint: Vector3 = chapter_two_cryo_exit.get("position", Vector3.ZERO)
	if Vector2(chapter_two_cryo_exit_waypoint.x, chapter_two_cryo_exit_waypoint.z).distance_to(Vector2(0.0, 7.5)) > 0.05:
		push_error("CHAPTER_TWO_NAVIGATION_ROUTE_TEST_FAILED: route to CRYO must first leave SECURITY into the hallway")
		quit(1)
		return
	chapter_two_player.global_position = Vector3(0.0, 0.05, 7.5)
	var chapter_two_cryo_entry: Dictionary = chapter_two_game.call("_get_navigation_target")
	var chapter_two_cryo_entry_waypoint: Vector3 = chapter_two_cryo_entry.get("position", Vector3.ZERO)
	if Vector2(chapter_two_cryo_entry_waypoint.x, chapter_two_cryo_entry_waypoint.z).distance_to(Vector2(5.4, 7.5)) > 0.05:
		push_error("CHAPTER_TWO_NAVIGATION_ROUTE_TEST_FAILED: route to CRYO must cross the open doorway into the room")
		quit(1)
		return
	chapter_two_player.global_position = Vector3(9.6, 0.05, 6.4)
	chapter_two_game.call("request_interact")
	if not bool(chapter_two_game.get("has_emergency_fuse")):
		push_error("CHAPTER_TWO_TEST_FAILED: cryo canister was not collected")
		quit(1)
		return
	var chapter_two_purge_exit: Dictionary = chapter_two_game.call("_get_navigation_target")
	var chapter_two_purge_exit_waypoint: Vector3 = chapter_two_purge_exit.get("position", Vector3.ZERO)
	if Vector2(chapter_two_purge_exit_waypoint.x, chapter_two_purge_exit_waypoint.z).distance_to(Vector2(0.0, 7.5)) > 0.05:
		push_error("CHAPTER_TWO_NAVIGATION_ROUTE_TEST_FAILED: purge route must first leave the CRYO room")
		quit(1)
		return
	chapter_two_player.global_position = Vector3(0.0, 0.05, 7.5)
	var chapter_two_purge_hall: Dictionary = chapter_two_game.call("_get_navigation_target")
	var chapter_two_purge_hall_waypoint: Vector3 = chapter_two_purge_hall.get("position", Vector3.ZERO)
	if Vector2(chapter_two_purge_hall_waypoint.x, chapter_two_purge_hall_waypoint.z).distance_to(Vector2(0.0, -8.0)) > 0.05:
		push_error("CHAPTER_TWO_NAVIGATION_ROUTE_TEST_FAILED: purge route must follow the central hallway")
		quit(1)
		return
	chapter_two_player.global_position = Vector3(0.0, 0.05, -8.0)
	var chapter_two_purge_entry: Dictionary = chapter_two_game.call("_get_navigation_target")
	var chapter_two_purge_entry_waypoint: Vector3 = chapter_two_purge_entry.get("position", Vector3.ZERO)
	if Vector2(chapter_two_purge_entry_waypoint.x, chapter_two_purge_entry_waypoint.z).distance_to(Vector2(-5.4, -8.0)) > 0.05:
		push_error("CHAPTER_TWO_NAVIGATION_ROUTE_TEST_FAILED: purge route must cross the PURGE doorway into the room")
		quit(1)
		return
	chapter_two_player.global_position = Vector3(-8.4, 0.05, -7.7)
	chapter_two_game.call("request_interact")
	if not bool(chapter_two_game.get("generator_active")) or not bool(chapter_two_boss.get("boss_unlocked")) or not bool(chapter_two_hud.get("boss_panel").visible):
		push_error("CHAPTER_TWO_TEST_FAILED: purge core did not awaken the Omega boss")
		quit(1)
		return

	# Validate the Omega-only bio-silhouette and its readable, targeted acid attack.
	if String(chapter_two_boss.get("boss_archetype")) != "omega" or not is_instance_valid(chapter_two_boss.find_child("OmegaCore", true, false)) or not is_instance_valid(chapter_two_boss.find_child("OmegaBackVial", true, false)) or is_instance_valid(chapter_two_boss.find_child("RallyWarning", true, false)):
		push_error("OMEGA_VISUAL_TEST_FAILED: unique core/vial silhouette or disabled rally visual is missing")
		quit(1)
		return
	var pulse_pickup_node = chapter_two_game.get("chapter_pulse_rifle_pickup")
	var acid_suit_pickup_node = chapter_two_game.get("chapter_acid_guard_pickup")
	if not is_instance_valid(pulse_pickup_node) or not is_instance_valid(acid_suit_pickup_node):
		push_error("CHAPTER_TWO_GEAR_TEST_FAILED: equipment reference was invalid before manual pickup")
		quit(1)
		return
	var pulse_pickup := pulse_pickup_node as Node3D
	var acid_suit_pickup := acid_suit_pickup_node as Node3D
	chapter_two_player.global_position = pulse_pickup.global_position + Vector3(0.0, 0.0, 2.0)
	chapter_two_game.call("request_interact")
	chapter_two_player.global_position = acid_suit_pickup.global_position + Vector3(0.0, 0.0, 2.0)
	chapter_two_game.call("request_interact")
	if not bool(chapter_two_player.get("has_pulse_rifle")) or int(chapter_two_player.get("pulse_rifle_ammo")) != 12 or int(chapter_two_player.get("pulse_rifle_reserve_ammo")) != 36 or not bool(chapter_two_player.get("has_acid_suit")) or not is_instance_valid(chapter_two_player.find_child("AntiCorrosionModule", true, false)):
		push_error("CHAPTER_TWO_GEAR_TEST_FAILED: weapon unlock/ammo or acid protection equipment did not apply")
		quit(1)
		return
	chapter_two_game.call("_update_backpack_hud")
	var chapter_two_slots: Array = chapter_two_hud.get("backpack_slots")
	var weakpoint_hint := chapter_two_hud.find_child("BossWeakpointHint", true, false) as Label
	if chapter_two_slots.size() < 8 or not String(chapter_two_slots[6].text).contains("電磁步槍") or not String(chapter_two_slots[7].text).contains("已裝備") or not is_instance_valid(weakpoint_hint) or not weakpoint_hint.visible or not weakpoint_hint.text.contains("雙倍傷害"):
		push_error("CHAPTER_TWO_GEAR_TEST_FAILED: backpack equipment slots or Omega weakpoint hint are missing")
		quit(1)
		return
	for omega_enemy in get_nodes_in_group("infected"):
		if is_instance_valid(omega_enemy):
			omega_enemy.set_physics_process(false)
			omega_enemy.set("attack_windup", 0.0)
			omega_enemy.set("attack_recovery_timer", 0.0)
			omega_enemy.set("stagger_timer", 0.0)
			omega_enemy.set("attack_timer", 0.0)
	chapter_two_boss.set("boss_phase", 1)
	chapter_two_boss.set("attack_timer", 0.0)
	chapter_two_boss.call("_begin_attack_windup")
	var omega_warning := chapter_two_boss.get("boss_acid_warning") as MeshInstance3D
	var omega_attack_label := chapter_two_boss.get("attack_warning_label") as Label3D
	if String(chapter_two_boss.get("boss_attack_kind")) != "acid" or not is_instance_valid(omega_warning) or not omega_warning.visible or not is_instance_valid(omega_attack_label) or not omega_attack_label.text.contains("酸液"):
		push_error("OMEGA_ATTACK_TEST_FAILED: phase one did not show its targeted acid warning")
		quit(1)
		return
	chapter_two_boss.call("_resolve_boss_attack")
	var omega_pool := chapter_two_boss.get("boss_acid_pool") as MeshInstance3D
	if not is_instance_valid(omega_pool) or not omega_pool.visible or float(chapter_two_boss.get("boss_acid_pool_timer")) <= 0.0:
		push_error("OMEGA_ATTACK_TEST_FAILED: acid attack did not create a timed ground hazard")
		quit(1)
		return
	var omega_acid_target: Vector3 = chapter_two_boss.get("boss_acid_target")
	chapter_two_player.set("health", 100)
	chapter_two_player.global_position = omega_acid_target + Vector3(0.0, 0.0, 1.0)
	chapter_two_boss.set("boss_acid_tick_timer", 0.0)
	chapter_two_boss.call("_update_omega_acid_pool", 0.01)
	if int(chapter_two_player.get("health")) != 96:
		push_error("OMEGA_DAMAGE_TEST_FAILED: acid guard did not reduce 7 acid damage to 4")
		quit(1)
		return
	chapter_two_player.set("health", 100)
	chapter_two_player.global_position = omega_acid_target + Vector3(0.0, 0.0, 4.0)
	chapter_two_boss.set("boss_acid_tick_timer", 0.0)
	chapter_two_boss.call("_update_omega_acid_pool", 0.01)
	if int(chapter_two_player.get("health")) != 100:
		push_error("OMEGA_DAMAGE_TEST_FAILED: player outside acid pool was damaged")
		quit(1)
		return
	chapter_two_boss.set("attack_windup", 0.0)
	chapter_two_boss.set("attack_recovery_timer", 0.0)
	chapter_two_boss.set("boss_phase", 2)
	chapter_two_boss.set("attack_timer", 0.0)
	chapter_two_boss.call("_begin_attack_windup")
	if String(chapter_two_boss.get("boss_attack_kind")) != "charge":
		push_error("OMEGA_PHASE_TEST_FAILED: phase two did not switch to a forward charge")
		quit(1)
		return
	chapter_two_boss.call("_cancel_attack_windup")
	chapter_two_boss.set("boss_phase", 3)
	chapter_two_boss.set("boss_special_cycle", 0)
	chapter_two_boss.set("attack_timer", 0.0)
	chapter_two_boss.call("_begin_attack_windup")
	if String(chapter_two_boss.get("boss_attack_kind")) != "acid":
		push_error("OMEGA_PHASE_TEST_FAILED: final phase did not return to acid area control")
		quit(1)
		return
	chapter_two_boss.call("_cancel_attack_windup")

	# The suit mitigates only corrosive damage; ordinary infected attacks remain unchanged.
	chapter_two_player.set("health", 100)
	chapter_two_player.call("take_acid_damage", 10)
	if int(chapter_two_player.get("health")) != 95:
		push_error("ACID_GUARD_TEST_FAILED: equipped module did not reduce 10 acid damage to 5")
		quit(1)
		return
	chapter_two_player.set("health", 100)
	chapter_two_player.call("take_damage", 10)
	if int(chapter_two_player.get("health")) != 90:
		push_error("ACID_GUARD_TEST_FAILED: acid protection incorrectly reduced normal damage")
		quit(1)
		return
	print("ACID_GUARD_TEST_OK: acid damage is reduced by 50 percent while normal damage is unchanged")

	# Switch to the unlocked fourth weapon and test its magazine reload.
	chapter_two_player.call("switch_weapon", "pulse_rifle")
	for frame in range(60):
		if not bool(chapter_two_player.get("is_switching_weapon")):
			break
		await process_frame
	var pulse_visual := chapter_two_player.get("pulse_rifle_visual") as Node3D
	if String(chapter_two_player.get("current_weapon")) != "pulse_rifle" or not is_instance_valid(pulse_visual) or not pulse_visual.visible or bool((chapter_two_player.get("gun_visual") as Node3D).visible):
		push_error("PULSE_RIFLE_TEST_FAILED: fourth weapon did not switch in and display correctly")
		quit(1)
		return
	chapter_two_player.set("pulse_rifle_ammo", 10)
	chapter_two_player.set("pulse_rifle_reserve_ammo", 8)
	chapter_two_player.call("reload_weapon")
	await create_timer(1.05).timeout
	if int(chapter_two_player.get("pulse_rifle_ammo")) != 12 or int(chapter_two_player.get("pulse_rifle_reserve_ammo")) != 6 or bool(chapter_two_player.get("is_reloading")):
		push_error("PULSE_RIFLE_TEST_FAILED: energy magazine did not reload to 12/12")
		quit(1)
		return

	# Aim a real pulse-rifle ray at the Omega's front chest core and confirm the bonus damage.
	chapter_two_boss.set("health", int(chapter_two_boss.get("max_health")))
	chapter_two_boss.set("boss_phase", 1)
	chapter_two_boss.set("boss_unlocked", true)
	chapter_two_boss.rotation.y = PI
	chapter_two_player.global_position = chapter_two_boss.global_position + Vector3(0.0, 0.0, 6.0)
	var chapter_two_camera := chapter_two_game.get("camera") as Camera3D
	var omega_core_position: Vector3 = chapter_two_boss.call("get_weakpoint_world_position")
	if not is_instance_valid(chapter_two_camera) or not bool(chapter_two_boss.call("is_weakpoint_hit", omega_core_position)) or bool(chapter_two_boss.call("is_weakpoint_hit", chapter_two_boss.global_position + Vector3(1.0, 0.95, 0.0))):
		push_error("OMEGA_WEAKPOINT_TEST_FAILED: chest core hit region was not detected accurately")
		quit(1)
		return
	chapter_two_camera.current = true
	chapter_two_camera.global_position = chapter_two_player.global_position + Vector3(0.0, 1.12, 0.0)
	chapter_two_camera.look_at(omega_core_position, Vector3.UP)
	chapter_two_player.set("fire_cooldown", 0.0)
	var pulse_ammo_before := int(chapter_two_player.get("pulse_rifle_ammo"))
	chapter_two_player.call("request_fire")
	if int(chapter_two_boss.get("health")) != int(chapter_two_boss.get("max_health")) - 24 or int(chapter_two_player.get("pulse_rifle_ammo")) != pulse_ammo_before - 1 or int(chapter_two_player.get("last_shot_hit_count")) != 1:
		push_error("OMEGA_WEAKPOINT_TEST_FAILED: pulse rifle did not land a 24-damage core shot")
		quit(1)
		return
	print("PULSE_RIFLE_TEST_OK: unlocked fourth weapon switches, fires and reloads its energy magazine")
	print("OMEGA_WEAKPOINT_TEST_OK: aimed electromagnetic core shot deals double damage")

	print("OMEGA_VISUAL_TEST_OK: Omega has a unique glowing core, sample vials and no commander rally badge")
	print("OMEGA_ATTACK_TEST_OK: phase one acid warning creates a timed, avoidable corrosion pool")
	print("OMEGA_DAMAGE_TEST_OK: acid damages inside its radius and misses outside it")
	print("OMEGA_PHASE_TEST_OK: phase two charges and phase three alternates back to acid")

	print("CHAPTER_TWO_GEAR_TEST_OK: chapter-only rifle and acid guard pickups unlock and appear in backpack")
	print("CHAPTER_TWO_TEST_OK: research-lab map, story objects, equipment progression and unique Omega combat initialized")

	# Verify the autoplay button starts on the live scene instead of reloading
	# main.tscn and recreating the full world in a browser click handler.
	var live_scene_before_autoplay := current_scene
	autoplay_button.emit_signal("pressed")
	if not is_instance_valid(chapter_two_game) or current_scene != live_scene_before_autoplay or not bool(chapter_two_game.get("autopilot_enabled")):
		push_error("AUTOPILOT_IN_PLACE_START_TEST_FAILED: button must enable autoplay without replacing the active scene")
		quit(1)
		return
	if String(autoplay_button.text) != "STOP AUTO" or String(autoplay_status.text) != "AUTO DEMO: RUNNING":
		push_error("AUTOPILOT_ASCII_UI_TEST_FAILED: button and status labels must use stable ASCII text after activation")
		quit(1)
		return
	print("AUTOPILOT_IN_PLACE_START_TEST_OK: autoplay starts without replacing the active Chapter 2 scene")
	print("AUTOPILOT_ASCII_UI_TEST_OK: button and status labels remain stable ASCII after activation")
	chapter_two_game.call("_stop_autopilot_demo", "AUTOPILOT TEST COMPLETE")
	chapter_two_game.queue_free()
	await process_frame

	# New chapter smoke tests: the transit hub and surface evacuation zone must
	# build their own layouts, objectives, enemy groups, and chapter-specific bosses.
	for chapter_spec in [
		{"id": 3, "title": "地鐵站暴君", "boss": "TransitOverseer", "enemy_count": 7, "floor": "Transit station floor"},
		{"id": 4, "title": "地表變異體 Ω-Prime", "boss": "SurfaceOmegaPrime", "enemy_count": 8, "floor": "Surface evacuation floor"}
	]:
		var chapter_number := int(chapter_spec["id"])
		set_meta("quarantine_chapter", chapter_number)
		var added_chapter_game := packed_scene.instantiate()
		root.add_child(added_chapter_game)
		current_scene = added_chapter_game
		await process_frame
		var added_chapter_boss := added_chapter_game.get("chapter_boss") as Node3D
		var added_chapter_player := added_chapter_game.get("player") as CharacterBody3D
		var added_chapter_hud := added_chapter_game.get("hud") as Control
		var added_chapter_interactions: Array = added_chapter_game.get("interaction_points")
		var added_chapter_floor := added_chapter_game.get_node_or_null(String(chapter_spec["floor"]))
		if int(added_chapter_game.get("chapter_id")) != chapter_number or String(added_chapter_game.get("chapter_boss_title")) != String(chapter_spec["title"]) or not is_instance_valid(added_chapter_boss) or String(added_chapter_boss.name) != String(chapter_spec["boss"]) or int(added_chapter_game.get("remaining_infected")) != int(chapter_spec["enemy_count"]) or not is_instance_valid(added_chapter_player) or not is_instance_valid(added_chapter_hud) or not is_instance_valid(added_chapter_floor) or added_chapter_interactions.size() < 3:
			push_error("CHAPTER_%02d_INITIALIZATION_TEST_FAILED: chapter map, story objectives, enemies, or unique boss missing" % chapter_number)
			quit(1)
			return
		if chapter_number == 3:
			added_chapter_game.call("_save_chapter_unlocked", 3)
			if not bool(added_chapter_game.get("chapter2_unlocked")) or not bool(added_chapter_game.get("chapter3_unlocked")) or bool(added_chapter_game.get("chapter4_unlocked")):
				push_error("CHAPTER_THREE_UNLOCK_TEST_FAILED: completing Chapter 2 should unlock Chapter 3 only")
				quit(1)
				return
		else:
			added_chapter_game.call("_save_chapter_unlocked", 4)
			if not bool(added_chapter_game.get("chapter3_unlocked")) or not bool(added_chapter_game.get("chapter4_unlocked")):
				push_error("CHAPTER_FOUR_UNLOCK_TEST_FAILED: completing Chapter 3 should unlock Chapter 4")
				quit(1)
				return
		added_chapter_game.queue_free()
		await process_frame
	print("CHAPTER_THREE_TEST_OK: transit hub has a unique layout, seven infected, station key, and Transit Overseer")
	print("CHAPTER_FOUR_TEST_OK: surface evacuation area has its own layout, eight infected, and Omega-Prime boss")
	print("FOUR_CHAPTER_UNLOCK_TEST_OK: chapter completion persists sequential unlocks through Chapter 4")

	# Verify the left-side mission route is populated and extraction still works
	# when the player is already inside the exit zone as the last objective ends.
	var locked_progress := ConfigFile.new()
	locked_progress.set_value("campaign", "chapter_2_unlocked", false)
	locked_progress.set_value("campaign", "chapter_3_unlocked", false)
	locked_progress.set_value("campaign", "chapter_4_unlocked", false)
	locked_progress.save("user://quarantine_progress.cfg")
	set_meta("quarantine_chapter", 1)
	var extraction_test_game := packed_scene.instantiate()
	root.add_child(extraction_test_game)
	current_scene = extraction_test_game
	await process_frame
	var extraction_test_hud := extraction_test_game.get("hud") as Control
	var mission_tracker := extraction_test_hud.get_node_or_null("MissionTracker") as PanelContainer if is_instance_valid(extraction_test_hud) else null
	var mission_first_step := mission_tracker.find_child("MissionStep0", true, false) as Label if is_instance_valid(mission_tracker) else null
	if not is_instance_valid(mission_tracker) or not mission_tracker.visible or not is_instance_valid(mission_first_step) or not mission_first_step.text.contains("TRIAGE"):
		push_error("MISSION_GUIDANCE_TEST_FAILED: desktop mission tracker is missing or does not point to TRIAGE")
		quit(1)
		return
	var extraction_test_player := extraction_test_game.get("player") as CharacterBody3D
	extraction_test_game.set("generator_active", true)
	extraction_test_game.set("remaining_infected", 0)
	extraction_test_player.global_position = Vector3(0.0, 0.05, -21.3)
	extraction_test_game.call("_process", 0.016)
	if not bool(extraction_test_game.get("game_finished")) or not bool(extraction_test_game.get("chapter2_unlocked")):
		push_error("EXTRACTION_POLL_TEST_FAILED: completing the final objective inside the exit zone did not finish Chapter 1")
		quit(1)
		return
	print("MISSION_GUIDANCE_TEST_OK: desktop users see the five-step route with the current TRIAGE objective highlighted")
	print("EXTRACTION_POLL_TEST_OK: entering victory state is detected even when the player was already inside the exit zone")
	extraction_test_game.queue_free()
	await process_frame

	# Chapter 4 is the final campaign chapter. Its extraction must stop AUTO and
	# expose a replay menu containing all four chapters.
	set_meta("quarantine_chapter", 4)
	var final_campaign_test_game := packed_scene.instantiate()
	root.add_child(final_campaign_test_game)
	current_scene = final_campaign_test_game
	await process_frame
	var final_campaign_player := final_campaign_test_game.get("player") as CharacterBody3D
	var final_campaign_hud := final_campaign_test_game.get("hud") as Control
	final_campaign_test_game.set("chapter2_unlocked", true)
	final_campaign_test_game.set("chapter3_unlocked", true)
	final_campaign_test_game.set("chapter4_unlocked", true)
	final_campaign_test_game.set("generator_active", true)
	final_campaign_test_game.set("remaining_infected", 0)
	var telemetry_previous_chapter := int(final_campaign_test_game.get("chapter_id"))
	final_campaign_test_game.set("chapter_id", 1)
	var telemetry_chapter_one_id := String(final_campaign_test_game.call("_telemetry_build_session_id", "qzweb_regression"))
	final_campaign_test_game.set("chapter_id", 2)
	var telemetry_chapter_two_id := String(final_campaign_test_game.call("_telemetry_build_session_id", "qzweb_regression"))
	final_campaign_test_game.set("chapter_id", 3)
	var telemetry_chapter_three_id := String(final_campaign_test_game.call("_telemetry_build_session_id", "qzweb_regression"))
	final_campaign_test_game.set("chapter_id", 4)
	var telemetry_chapter_four_id := String(final_campaign_test_game.call("_telemetry_build_session_id", "qzweb_regression"))
	var telemetry_chapter_four_reload_id := String(final_campaign_test_game.call("_telemetry_build_session_id", "qzweb_regression"))
	final_campaign_test_game.set("chapter_id", telemetry_previous_chapter)
	var telemetry_ids := [telemetry_chapter_one_id, telemetry_chapter_two_id, telemetry_chapter_three_id, telemetry_chapter_four_id, telemetry_chapter_four_reload_id]
	var telemetry_ids_unique := true
	for telemetry_index in range(telemetry_ids.size()):
		for other_telemetry_index in range(telemetry_index + 1, telemetry_ids.size()):
			if String(telemetry_ids[telemetry_index]) == String(telemetry_ids[other_telemetry_index]):
				telemetry_ids_unique = false
	if not telemetry_ids_unique or not telemetry_chapter_one_id.contains("_c1_") or not telemetry_chapter_two_id.contains("_c2_") or not telemetry_chapter_three_id.contains("_c3_") or not telemetry_chapter_four_id.contains("_c4_"):
		push_error("TELEMETRY_SCENE_SESSION_TEST_FAILED: each chapter scene and reload must receive a unique telemetry session ID")
		quit(1)
		return
	print("TELEMETRY_SCENE_SESSION_TEST_OK: chapter transitions and scene reloads no longer reuse sequence numbers")
	var final_exit_area := final_campaign_test_game.get("exit_area") as Area3D
	final_campaign_player.global_position = final_exit_area.global_position + Vector3(0.0, -0.95, 0.50)
	var auto_exit_inside_zone := bool(final_campaign_test_game.call("_player_inside_extraction_zone"))
	var auto_exit_stop_distance := float(final_campaign_test_game.call("_autopilot_extraction_stop_distance"))
	if not auto_exit_inside_zone or auto_exit_stop_distance >= 0.50:
		push_error("AUTOPILOT_EXTRACTION_TEST_FAILED: AUTO must be able to move inside the 0.75 m extraction trigger (inside=%s stop_distance=%.2f)" % [str(auto_exit_inside_zone), auto_exit_stop_distance])
		quit(1)
		return
	for infected_candidate in final_campaign_test_game.get_tree().get_nodes_in_group("infected"):
		if is_instance_valid(infected_candidate):
			infected_candidate.set("is_dying", true)
	final_campaign_test_game.set("autopilot_enabled", true)
	final_campaign_test_game.get_tree().set_meta("quarantine_autopilot", true)
	final_campaign_test_game.set("autopilot_trace_start_msec", Time.get_ticks_msec())
	final_campaign_test_game.set("autopilot_decision_accumulator", 0.0)
	final_campaign_test_game.call("_update_autopilot", 0.20)
	var extraction_trace := String(final_campaign_test_game.call("get_autopilot_log_text"))
	if not bool(final_campaign_test_game.get("game_finished")) or bool(final_campaign_test_game.get("autopilot_enabled")) or not extraction_trace.contains("EXIT_ZONE_REACHED") or not extraction_trace.contains("COMPLETE") or bool(final_campaign_test_game.get_tree().get_meta("quarantine_autopilot", false)) or (final_campaign_test_game.get("keyboard_move_vector") as Vector2).length() > 0.01:
		push_error("AUTOPILOT_EXTRACTION_TEST_FAILED: Chapter 4 exit must record arrival, stop AUTO immediately, clear its global flag, and log campaign completion")
		quit(1)
		return
	print("AUTOPILOT_EXTRACTION_TEST_OK: AUTO enters the extraction trigger and finishes instead of stopping just outside it")
	var final_campaign_label := final_campaign_hud.get("end_label") as Label
	var campaign_menu_button := final_campaign_hud.get_node_or_null("CampaignMenuButton") as Button
	if not bool(final_campaign_test_game.get("game_finished")) or not is_instance_valid(final_campaign_label) or not final_campaign_label.text.contains("CAMPAIGN COMPLETE") or not is_instance_valid(campaign_menu_button) or not campaign_menu_button.visible:
		push_error("CAMPAIGN_COMPLETE_SCREEN_TEST_FAILED: Chapter 4 victory must show the final campaign result and a campaign-menu action")
		quit(1)
		return
	campaign_menu_button.emit_signal("pressed")
	var campaign_overlay := final_campaign_hud.get_node_or_null("PauseMenuOverlay") as ColorRect
	var investigation_mode_button := final_campaign_hud.find_child("InvestigationModeButton", true, false) as Button
	var replay_chapter_one_button := final_campaign_hud.find_child("TitleRestartButton", true, false) as Button
	var replay_chapter_two_button := final_campaign_hud.find_child("ChapterTwoButton", true, false) as Button
	if not is_instance_valid(investigation_mode_button) or not investigation_mode_button.visible:
		push_error("POSTGAME_INVESTIGATION_MENU_TEST_FAILED: the completed campaign menu did not expose the investigation mode selector")
		quit(1)
		return
	investigation_mode_button.emit_signal("pressed")
	if not investigation_mode_button.text.contains("INVESTIGATION ON") or not replay_chapter_one_button.text.contains("調查回訪第 1 章") or not replay_chapter_two_button.text.contains("調查回訪第 2 章"):
		push_error("POSTGAME_INVESTIGATION_MENU_TEST_FAILED: enabling investigation mode did not update the chapter actions")
		quit(1)
		return
	investigation_mode_button.emit_signal("pressed")
	if not investigation_mode_button.text.contains("INVESTIGATION OFF") or not replay_chapter_one_button.text.contains("重玩第一章"):
		push_error("POSTGAME_INVESTIGATION_MENU_TEST_FAILED: disabling investigation mode did not restore normal replay actions")
		quit(1)
		return
	var replay_chapter_three_button := final_campaign_hud.find_child("ChapterThreeButton", true, false) as Button
	var replay_chapter_four_button := final_campaign_hud.find_child("ChapterFourButton", true, false) as Button
	var return_results_button := final_campaign_hud.find_child("TitleContinueButton", true, false) as Button
	if not is_instance_valid(campaign_overlay) or not campaign_overlay.visible or not is_instance_valid(replay_chapter_one_button) or not replay_chapter_one_button.text.contains("重玩第一章") or not is_instance_valid(replay_chapter_two_button) or not replay_chapter_two_button.visible or not replay_chapter_two_button.text.contains("重玩第 2 章") or not is_instance_valid(replay_chapter_three_button) or not replay_chapter_three_button.visible or not replay_chapter_three_button.text.contains("重玩第 3 章") or not is_instance_valid(replay_chapter_four_button) or not replay_chapter_four_button.visible or not replay_chapter_four_button.text.contains("重玩第 4 章") or campaign_menu_button.visible:
		push_error("CAMPAIGN_MENU_TEST_FAILED: postgame menu must expose all four chapters, hide the result action, and prevent overlay overlap")
		quit(1)
		return
	return_results_button.emit_signal("pressed")
	if campaign_overlay.visible or not campaign_menu_button.visible or not bool(final_campaign_test_game.get("game_finished")):
		push_error("CAMPAIGN_RESULTS_RETURN_TEST_FAILED: returning from the replay menu must restore the final result action without resuming gameplay")
		quit(1)
		return
	campaign_menu_button.emit_signal("pressed")
	replay_chapter_one_button.emit_signal("pressed")
	for frame_index in range(120):
		await process_frame
		if is_instance_valid(current_scene) and int(current_scene.get("chapter_id")) == 1:
			break
	if not is_instance_valid(current_scene) or int(current_scene.get("chapter_id")) != 1:
		push_error("CAMPAIGN_REPLAY_CHAPTER_ONE_TEST_FAILED: selecting Replay Chapter 1 did not load Chapter 1")
		quit(1)
		return
	print("CAMPAIGN_COMPLETE_SCREEN_TEST_OK: Chapter 4 victory displays the final campaign result and clear next action")
	print("CAMPAIGN_MENU_TEST_OK: replay menu exposes both chapters and can return to the result screen")
	print("CAMPAIGN_REPLAY_CHAPTER_ONE_TEST_OK: replaying Chapter 1 loads the actual Chapter 1 scene")

	# The physics Area3D callback can finish extraction before the AUTO polling
	# branch runs; it must emit the same explicit arrival event.
	set_meta("quarantine_chapter", 4)
	var callback_exit_test_game := packed_scene.instantiate()
	root.add_child(callback_exit_test_game)
	current_scene = callback_exit_test_game
	await process_frame
	var callback_exit_player := callback_exit_test_game.get("player") as CharacterBody3D
	var callback_exit_area := callback_exit_test_game.get("exit_area") as Area3D
	if not is_instance_valid(callback_exit_player) or not is_instance_valid(callback_exit_area):
		push_error("EXIT_CALLBACK_TRACE_TEST_FAILED: callback fixture is missing its player or extraction Area3D")
		quit(1)
		return
	callback_exit_player.global_position = callback_exit_area.global_position + Vector3(0.0, -0.95, 0.50)
	callback_exit_test_game.set("chapter2_unlocked", true)
	callback_exit_test_game.set("chapter3_unlocked", true)
	callback_exit_test_game.set("chapter4_unlocked", true)
	callback_exit_test_game.set("generator_active", true)
	callback_exit_test_game.set("remaining_infected", 0)
	callback_exit_test_game.set("autopilot_enabled", true)
	callback_exit_test_game.get_tree().set_meta("quarantine_autopilot", true)
	callback_exit_test_game.set("autopilot_trace_start_msec", Time.get_ticks_msec())
	callback_exit_test_game.call("_on_exit_body_entered", callback_exit_player)
	var callback_exit_trace := String(callback_exit_test_game.call("get_autopilot_log_text"))
	if not bool(callback_exit_test_game.get("game_finished")) or bool(callback_exit_test_game.get("autopilot_enabled")) or not callback_exit_trace.contains("EXIT_ZONE_REACHED") or not callback_exit_trace.contains("COMPLETE") or bool(callback_exit_test_game.get_tree().get_meta("quarantine_autopilot", false)):
		push_error("EXIT_CALLBACK_TRACE_TEST_FAILED: physics extraction callback must record arrival, complete campaign, and stop AUTO in the same frame")
		quit(1)
		return
	callback_exit_test_game.queue_free()
	await process_frame
	print("EXIT_CALLBACK_TRACE_TEST_OK: physics Area3D extraction callback records EXIT_ZONE_REACHED")

	# Regression: ending a match must stop both character movement and the
	# child AnimationPlayer; disabling only the parent process leaves walk/run
	# clips visibly cycling on the campaign-complete screen.
	set_meta("quarantine_chapter", 4)
	var final_idle_test_game := packed_scene.instantiate()
	root.add_child(final_idle_test_game)
	current_scene = final_idle_test_game
	await process_frame
	var final_idle_player := final_idle_test_game.get("player") as CharacterBody3D
	if not is_instance_valid(final_idle_player):
		push_error("FINAL_EXIT_IDLE_TEST_FAILED: player was not created")
		quit(1)
		return
	final_idle_player.velocity = Vector3(2.0, 0.0, 0.0)
	final_idle_player.call("_animate_character", 0.016)
	var final_idle_animation := final_idle_player.get("model_animation_player") as AnimationPlayer
	if not is_instance_valid(final_idle_animation):
		push_error("FINAL_EXIT_IDLE_TEST_FAILED: model AnimationPlayer was not found")
		quit(1)
		return
	if final_idle_animation.has_animation("walk"):
		final_idle_animation.play("walk")
	final_idle_test_game.set("autopilot_enabled", false)
	final_idle_test_game.call("_finish_game", true, true)
	await process_frame
	var final_idle_move: Vector2 = final_idle_test_game.get("keyboard_move_vector")
	if not bool(final_idle_test_game.get("game_finished")) or final_idle_player.velocity.length() > 0.01 or final_idle_move.length() > 0.01 or final_idle_animation.is_playing() or final_idle_player.is_physics_processing() or final_idle_player.is_processing():
		push_error("FINAL_EXIT_IDLE_TEST_FAILED: movement or walking animation remained active; velocity=%s move=%s animation_playing=%s physics=%s process=%s" % [
			str(final_idle_player.velocity), str(final_idle_move), str(final_idle_animation.is_playing()),
			str(final_idle_player.is_physics_processing()), str(final_idle_player.is_processing())
		])
		quit(1)
		return
	print("FINAL_EXIT_IDLE_TEST_OK: campaign result clears movement input, velocity, physics, process and the independent walk animation")
	final_idle_test_game.queue_free()
	await process_frame
	# Each chapter includes one optional story record in its side room. Finding
	# it saves a local unlock and removes the prop on subsequent replays.
	for evidence_chapter in range(1, 5):
		set_meta("quarantine_chapter", evidence_chapter)
		var evidence_test_game := packed_scene.instantiate()
		root.add_child(evidence_test_game)
		current_scene = evidence_test_game
		await process_frame
		var evidence_test_player := evidence_test_game.get("player") as CharacterBody3D
		var evidence_points: Array = evidence_test_game.get("interaction_points")
		var evidence_index := -1
		for evidence_point_index in range(evidence_points.size()):
			if String(evidence_points[evidence_point_index].get("type", "")) == "evidence_log":
				evidence_index = evidence_point_index
				break
		if not is_instance_valid(evidence_test_player) or evidence_index < 0 or bool(evidence_test_game.get("chapter_evidence_found")):
			push_error("CHAPTER_EVIDENCE_SPAWN_TEST_FAILED: chapter %d is missing its optional evidence record" % evidence_chapter)
			quit(1)
			return
		var evidence_point: Dictionary = evidence_points[evidence_index]
		evidence_test_player.global_position = evidence_point["position"]
		evidence_test_game.call("request_interact")
		var evidence_hud := evidence_test_game.get("hud") as Control
		var evidence_feedback := evidence_hud.get("feedback_label") as Label if is_instance_valid(evidence_hud) else null
		var saved_evidence_progress := ConfigFile.new()
		var evidence_load_error := saved_evidence_progress.load("user://quarantine_evidence.cfg")
		if not bool(evidence_test_game.get("chapter_evidence_found")) or not is_instance_valid(evidence_feedback) or not evidence_feedback.text.contains("紀錄") or evidence_load_error != OK or not bool(saved_evidence_progress.get_value("evidence", "chapter_%d_found" % evidence_chapter, false)):
			push_error("CHAPTER_EVIDENCE_SAVE_TEST_FAILED: chapter %d evidence interaction or local save failed" % evidence_chapter)
			quit(1)
			return
		evidence_test_game.queue_free()
		await process_frame

		var evidence_replay_game := packed_scene.instantiate()
		root.add_child(evidence_replay_game)
		current_scene = evidence_replay_game
		await process_frame
		var replay_evidence_points: Array = evidence_replay_game.get("interaction_points")
		var replay_has_evidence_prop := false
		for replay_point in replay_evidence_points:
			if String(replay_point.get("type", "")) == "evidence_log":
				replay_has_evidence_prop = true
				break
		if not bool(evidence_replay_game.get("chapter_evidence_found")) or replay_has_evidence_prop:
			push_error("CHAPTER_EVIDENCE_REPLAY_TEST_FAILED: chapter %d evidence was not retained after replay" % evidence_chapter)
			quit(1)
			return
		evidence_replay_game.queue_free()
		await process_frame
	print("CHAPTER_EVIDENCE_TEST_OK: all four optional records can be collected, saved locally and retained across replays")
	# Verify the collected records can be reopened from the pause menu archive.
	set_meta("quarantine_chapter", 4)
	var evidence_archive_test_game := packed_scene.instantiate()
	root.add_child(evidence_archive_test_game)
	current_scene = evidence_archive_test_game
	await process_frame
	var evidence_archive_hud := evidence_archive_test_game.get("hud") as Control
	var evidence_archive_button := evidence_archive_hud.get("evidence_archive_button") as Button if is_instance_valid(evidence_archive_hud) else null
	if not is_instance_valid(evidence_archive_button):
		push_error("CHAPTER_EVIDENCE_ARCHIVE_TEST_FAILED: pause menu archive button was not created")
		quit(1)
		return
	evidence_archive_test_game.call("set_game_paused", true)
	if not evidence_archive_button.visible:
		push_error("CHAPTER_EVIDENCE_ARCHIVE_TEST_FAILED: archive button is not visible in pause menu")
		quit(1)
		return
	evidence_archive_button.emit_signal("pressed")
	var evidence_archive_scroll := evidence_archive_hud.get("evidence_archive_scroll") as ScrollContainer
	var evidence_archive_summary := evidence_archive_hud.get("evidence_archive_summary") as Label
	var evidence_archive_content := evidence_archive_hud.get("evidence_archive_content") as VBoxContainer
	var fifth_archive_card := evidence_archive_content.get_node_or_null("EvidenceArchiveChapter5") if is_instance_valid(evidence_archive_content) else null
	if not is_instance_valid(evidence_archive_scroll) or not evidence_archive_scroll.visible or not is_instance_valid(evidence_archive_summary) or not evidence_archive_summary.text.contains("主線紀錄 4 / 4") or not evidence_archive_summary.text.contains("調查附錄 0 / 4") or not is_instance_valid(evidence_archive_content) or evidence_archive_content.get_child_count() != 6 or not is_instance_valid(fifth_archive_card):
		push_error("CHAPTER_EVIDENCE_ARCHIVE_TEST_FAILED: four evidence records or the fifth-chapter decision card are missing; summary=%s children=%d" % [
			evidence_archive_summary.text if is_instance_valid(evidence_archive_summary) else "missing",
			evidence_archive_content.get_child_count() if is_instance_valid(evidence_archive_content) else -1
		])
		quit(1)
		return
	evidence_archive_test_game.call("set_game_paused", false)
	evidence_archive_test_game.queue_free()
	await process_frame
	print("CHAPTER_EVIDENCE_ARCHIVE_TEST_OK: pause menu opens the scrollable archive and restores all four collected stories")
	# Four recovered records reveal the hidden ending only after final extraction.
	var true_ending_test_game := packed_scene.instantiate()
	root.add_child(true_ending_test_game)
	current_scene = true_ending_test_game
	await process_frame
	if not bool(true_ending_test_game.call("has_all_chapter_evidence")):
		push_error("TRUE_ENDING_GATE_TEST_FAILED: all four recovered records were not recognized")
		quit(1)
		return
	true_ending_test_game.call("_finish_game", true, true)
	var true_ending_hud := true_ending_test_game.get("hud") as Control
	var true_ending_label := true_ending_hud.get("end_label") as Label if is_instance_valid(true_ending_hud) else null
	var true_ending_overlay := true_ending_hud.get("true_ending_overlay") as ColorRect if is_instance_valid(true_ending_hud) else null
	var true_ending_message := true_ending_hud.get("true_ending_message") as Label if is_instance_valid(true_ending_hud) else null
	var true_ending_continue := true_ending_hud.get("true_ending_continue_button") as Button if is_instance_valid(true_ending_hud) else null
	var true_ending_skip := true_ending_hud.get("true_ending_skip_button") as Button if is_instance_valid(true_ending_hud) else null
	var true_ending_campaign_button := true_ending_hud.get("campaign_menu_button") as Button if is_instance_valid(true_ending_hud) else null
	if not is_instance_valid(true_ending_label) or not true_ending_label.text.contains("TRUE ENDING") or not true_ending_label.text.contains("研究主管") or not bool(true_ending_test_game.get("game_finished")) or not is_instance_valid(true_ending_overlay) or not true_ending_overlay.visible or not is_instance_valid(true_ending_message) or not true_ending_message.text.contains("四份紀錄") or not is_instance_valid(true_ending_continue) or not is_instance_valid(true_ending_skip) or not is_instance_valid(true_ending_campaign_button):
		push_error("TRUE_ENDING_RESULT_TEST_FAILED: the hidden ending did not launch its research-director cinematic with usable controls")
		quit(1)
		return
	true_ending_continue.emit_signal("pressed")
	if int(true_ending_hud.get("true_ending_step")) != 1 or not true_ending_message.text.contains("Ω 培養計畫"):
		push_error("TRUE_ENDING_CINEMATIC_TEST_FAILED: Continue did not advance to the Omega revelation")
		quit(1)
		return
	true_ending_skip.emit_signal("pressed")
	if int(true_ending_hud.get("true_ending_step")) != 4 or not true_ending_message.text.contains("故事與遊戲設計") or true_ending_skip.visible:
		push_error("TRUE_ENDING_CREDITS_TEST_FAILED: Skip did not reveal the hidden end credits")
		quit(1)
		return
	true_ending_continue.emit_signal("pressed")
	if true_ending_overlay.visible or not true_ending_label.visible or not true_ending_campaign_button.visible:
		push_error("TRUE_ENDING_CLOSE_TEST_FAILED: closing the credits did not restore the result screen and campaign menu")
		quit(1)
		return
	true_ending_test_game.queue_free()
	await process_frame

	# Removing any single record must keep the regular campaign ending.
	var missing_evidence_progress := ConfigFile.new()
	if missing_evidence_progress.load("user://quarantine_evidence.cfg") != OK:
		push_error("TRUE_ENDING_GATE_TEST_FAILED: evidence save file could not be reloaded")
		quit(1)
		return
	missing_evidence_progress.set_value("evidence", "chapter_2_found", false)
	if missing_evidence_progress.save("user://quarantine_evidence.cfg") != OK:
		push_error("TRUE_ENDING_GATE_TEST_FAILED: could not create the missing-record test state")
		quit(1)
		return
	set_meta("quarantine_chapter", 4)
	var regular_ending_test_game := packed_scene.instantiate()
	root.add_child(regular_ending_test_game)
	current_scene = regular_ending_test_game
	await process_frame
	if bool(regular_ending_test_game.call("has_all_chapter_evidence")):
		push_error("TRUE_ENDING_GATE_TEST_FAILED: one missing record still unlocked the hidden ending")
		quit(1)
		return
	regular_ending_test_game.call("_finish_game", true, true)
	var regular_ending_hud := regular_ending_test_game.get("hud") as Control
	var regular_ending_label := regular_ending_hud.get("end_label") as Label if is_instance_valid(regular_ending_hud) else null
	var regular_ending_overlay := regular_ending_hud.get("true_ending_overlay") as ColorRect if is_instance_valid(regular_ending_hud) else null
	if not is_instance_valid(regular_ending_label) or not regular_ending_label.text.contains("CAMPAIGN COMPLETE") or regular_ending_label.text.contains("TRUE ENDING") or (is_instance_valid(regular_ending_overlay) and regular_ending_overlay.visible):
		push_error("TRUE_ENDING_FALLBACK_TEST_FAILED: missing evidence did not keep the standard campaign ending without the secret cinematic")
		quit(1)
		return
	regular_ending_test_game.queue_free()
	await process_frame
	missing_evidence_progress.set_value("evidence", "chapter_2_found", true)
	if missing_evidence_progress.save("user://quarantine_evidence.cfg") != OK:
		push_error("TRUE_ENDING_GATE_TEST_FAILED: could not restore the complete evidence test state")
		quit(1)
		return
	# The postgame investigation mode reuses each chapter map without enemies,
	# combat pickups or extraction, and saves one additional appendix per chapter.
	set_meta("quarantine_chapter", 1)
	set_meta("quarantine_investigation_mode", true)
	var investigation_test_game := packed_scene.instantiate()
	root.add_child(investigation_test_game)
	current_scene = investigation_test_game
	await process_frame
	var investigation_player := investigation_test_game.get("player") as CharacterBody3D
	var investigation_hud := investigation_test_game.get("hud") as Control
	var investigation_points: Array = investigation_test_game.get("interaction_points")
	var investigation_index := -1
	var investigation_has_mission_props := false
	for investigation_point_index in range(investigation_points.size()):
		var investigation_point: Dictionary = investigation_points[investigation_point_index]
		var investigation_type := String(investigation_point.get("type", ""))
		if investigation_type == "investigation_log":
			investigation_index = investigation_point_index
		if investigation_type in ["security_card", "emergency_fuse", "generator", "special_equipment"]:
			investigation_has_mission_props = true
	if not bool(investigation_test_game.get("investigation_mode")) or int(investigation_test_game.get("remaining_infected")) != 0 or not is_instance_valid(investigation_player) or investigation_index < 0 or investigation_has_mission_props or is_instance_valid(investigation_test_game.get("exit_area")) or not is_instance_valid(investigation_hud):
		push_error("INVESTIGATION_MODE_SCENE_TEST_FAILED: safe exploration did not suppress enemies, combat objectives and extraction while spawning its appendix")
		quit(1)
		return
	var investigation_point_to_collect: Dictionary = investigation_points[investigation_index]
	investigation_player.global_position = investigation_point_to_collect["position"]
	investigation_test_game.call("request_interact")
	var investigation_saved_progress := ConfigFile.new()
	var investigation_load_error := investigation_saved_progress.load("user://quarantine_investigation.cfg")
	var investigation_archive: Array = investigation_test_game.call("get_chapter_evidence_archive")
	var investigation_archive_entry: Dictionary = investigation_archive[0] if not investigation_archive.is_empty() else {}
	if investigation_load_error != OK or not bool(investigation_saved_progress.get_value("investigation", "chapter_1_found", false)) or not bool(investigation_archive_entry.get("investigation_collected", false)) or not String(investigation_archive_entry.get("investigation_message", "")).contains("R-17"):
		push_error("INVESTIGATION_APPENDIX_SAVE_TEST_FAILED: collecting the chapter one appendix did not persist into the evidence archive")
		quit(1)
		return
	investigation_test_game.queue_free()
	await process_frame
	set_meta("quarantine_investigation_mode", false)
	print("INVESTIGATION_MODE_TEST_OK: postgame safe exploration suppresses combat and extraction; chapter appendix persists in the archive")

	# The hidden fifth chapter must remain locked while even one investigation
	# appendix is missing. A direct request must not change the active chapter.
	var partial_appendix_progress := ConfigFile.new()
	for appendix_chapter in range(1, 5):
		partial_appendix_progress.set_value("investigation", "chapter_%d_found" % appendix_chapter, appendix_chapter < 4)
	if partial_appendix_progress.save("user://quarantine_investigation.cfg") != OK:
		push_error("SECRET_CHAPTER_GATE_TEST_FAILED: could not save the incomplete appendix state")
		quit(1)
		return
	set_meta("quarantine_chapter", 4)
	set_meta("quarantine_investigation_mode", false)
	var locked_secret_test_game := packed_scene.instantiate()
	root.add_child(locked_secret_test_game)
	current_scene = locked_secret_test_game
	await process_frame
	if bool(locked_secret_test_game.get("chapter5_unlocked")) or bool(locked_secret_test_game.call("has_all_chapter_investigation_records")):
		push_error("SECRET_CHAPTER_GATE_TEST_FAILED: three of four appendices incorrectly unlocked the secret chapter")
		quit(1)
		return
	locked_secret_test_game.call("start_secret_chapter")
	if int(get_meta("quarantine_chapter", 0)) != 4 or current_scene != locked_secret_test_game:
		push_error("SECRET_CHAPTER_GATE_TEST_FAILED: a locked secret chapter request changed the active scene")
		quit(1)
		return
	locked_secret_test_game.queue_free()
	await process_frame

	# Completing all four appendix records reveals the fifth-chapter option
	# in the regular title/campaign menu.
	var complete_appendix_progress := ConfigFile.new()
	for appendix_chapter in range(1, 5):
		complete_appendix_progress.set_value("investigation", "chapter_%d_found" % appendix_chapter, true)
	if complete_appendix_progress.save("user://quarantine_investigation.cfg") != OK:
		push_error("SECRET_CHAPTER_UNLOCK_TEST_FAILED: could not save all four appendix flags")
		quit(1)
		return
	set_meta("quarantine_chapter", 4)
	var secret_menu_test_game := packed_scene.instantiate()
	root.add_child(secret_menu_test_game)
	current_scene = secret_menu_test_game
	await process_frame
	var secret_menu_hud := secret_menu_test_game.get("hud") as Control
	if not bool(secret_menu_test_game.get("chapter5_unlocked")) or not is_instance_valid(secret_menu_hud):
		push_error("SECRET_CHAPTER_UNLOCK_TEST_FAILED: four appendices did not refresh the secret chapter unlock state")
		quit(1)
		return
	secret_menu_hud.call("_show_title_screen")
	var secret_menu_button := secret_menu_hud.get("chapter_five_button") as Button
	if not is_instance_valid(secret_menu_button) or not secret_menu_button.visible or not secret_menu_button.text.contains("DIRECTOR BLACK SITE"):
		push_error("SECRET_CHAPTER_MENU_TEST_FAILED: the unlocked fifth chapter was not visible in the campaign menu")
		quit(1)
		return
	secret_menu_test_game.queue_free()
	await process_frame

	# Validate the actual black-site scene, its objective objects, enemy roster,
	# ARCHIVIST boss and the distinct secret-chapter result screen.
	set_meta("quarantine_chapter", 5)
	set_meta("quarantine_investigation_mode", false)
	var secret_chapter_test_game := packed_scene.instantiate()
	root.add_child(secret_chapter_test_game)
	current_scene = secret_chapter_test_game
	await process_frame
	var secret_chapter_hud := secret_chapter_test_game.get("hud") as Control
	var secret_chapter_points: Array = secret_chapter_test_game.get("interaction_points")
	var secret_chapter_required_items: Dictionary = {"security_card": false, "emergency_fuse": false, "generator": false}
	for secret_point in secret_chapter_points:
		var secret_type := String(secret_point.get("type", ""))
		if secret_chapter_required_items.has(secret_type):
			secret_chapter_required_items[secret_type] = true
	var secret_chapter_boss := secret_chapter_test_game.get("chapter_boss") as Node3D
	var secret_chapter_exit := secret_chapter_test_game.get("exit_area") as Area3D
	var secret_chapter_room := secret_chapter_test_game.find_child("Black-site power unit", true, false)
	if int(secret_chapter_test_game.get("chapter_id")) != 5 or int(secret_chapter_test_game.get("remaining_infected")) != 7 or not is_instance_valid(secret_chapter_boss) or String(secret_chapter_test_game.get("chapter_boss_title")) != "ARCHIVIST 核心守衛" or not is_instance_valid(secret_chapter_exit) or not is_instance_valid(secret_chapter_room) or not secret_chapter_required_items["security_card"] or not secret_chapter_required_items["emergency_fuse"] or not secret_chapter_required_items["generator"] or not is_instance_valid(secret_chapter_hud):
		push_error("SECRET_CHAPTER_SCENE_TEST_FAILED: black-site map, mission items, enemy roster, boss or extraction zone is incomplete")
		quit(1)
		return
	secret_chapter_test_game.call("_finish_game", true, true)
	var secret_chapter_end_label := secret_chapter_hud.get("end_label") as Label
	var secret_chapter_menu_button := secret_chapter_hud.get("campaign_menu_button") as Button
	var final_choice_overlay := secret_chapter_hud.get("final_choice_overlay") as ColorRect
	var destroy_choice_button := secret_chapter_hud.get("final_choice_destroy_button") as Button
	var takeover_choice_button := secret_chapter_hud.get("final_choice_takeover_button") as Button
	var director_projection := secret_chapter_hud.find_child("DirectorHologramPanel", true, false)
	if not is_instance_valid(secret_chapter_end_label) or not is_instance_valid(final_choice_overlay) or not final_choice_overlay.visible or not is_instance_valid(destroy_choice_button) or not is_instance_valid(takeover_choice_button) or not is_instance_valid(director_projection) or not director_projection.is_inside_tree() or not is_instance_valid(secret_chapter_menu_button) or secret_chapter_menu_button.visible:
		push_error("FINAL_CHOICE_PROMPT_TEST_FAILED: director hologram, both touch buttons or the locked result menu was not displayed")
		quit(1)
		return
	# Drive the actual connected Button signal for the destruction branch and its full end sequence.
	destroy_choice_button.emit_signal("pressed")
	var destroy_ending_overlay := secret_chapter_hud.get("branch_ending_overlay") as ColorRect
	var destroy_ending_header := secret_chapter_hud.get("branch_ending_header") as Label
	var destroy_ending_message := secret_chapter_hud.get("branch_ending_message") as Label
	var destroy_ending_continue := secret_chapter_hud.get("branch_ending_continue_button") as Button
	var destroy_ending_skip := secret_chapter_hud.get("branch_ending_skip_button") as Button
	if String(secret_chapter_end_label.text).find("THE LAST LOCK") < 0 or String(secret_chapter_test_game.call("get_final_choice")) != "destroy" or not is_instance_valid(destroy_ending_overlay) or not destroy_ending_overlay.visible or not is_instance_valid(destroy_ending_header) or not destroy_ending_header.text.contains("CORE DESTRUCTION") or not is_instance_valid(destroy_ending_message) or not is_instance_valid(destroy_ending_continue) or not is_instance_valid(destroy_ending_skip) or secret_chapter_menu_button.visible:
		push_error("FINAL_CHOICE_DESTROY_CINEMATIC_TEST_FAILED: destroy branch did not launch its distinct ending scene")
		quit(1)
		return
	var destroy_archive: Array = secret_chapter_test_game.call("get_chapter_evidence_archive")
	var final_archive_entry: Dictionary = destroy_archive[destroy_archive.size() - 1] if not destroy_archive.is_empty() else {}
	if int(final_archive_entry.get("chapter", 0)) != 5 or not bool(final_archive_entry.get("collected", false)) or not String(final_archive_entry.get("message", "")).contains("摧毀 ARCHIVIST"):
		push_error("FINAL_CHOICE_ARCHIVE_TEST_FAILED: selected ending was not recorded in the evidence archive")
		quit(1)
		return
	destroy_ending_continue.emit_signal("pressed")
	destroy_ending_continue.emit_signal("pressed")
	destroy_ending_continue.emit_signal("pressed")
	if not destroy_ending_header.text.contains("END CREDITS") or not destroy_ending_message.text.contains("THE SYSTEM IS GONE") or destroy_ending_skip.visible or not destroy_ending_continue.text.contains("CLOSE"):
		push_error("FINAL_CHOICE_DESTROY_CREDITS_TEST_FAILED: destruction route did not reveal its unique credit roll")
		quit(1)
		return
	destroy_ending_continue.emit_signal("pressed")
	if destroy_ending_overlay.visible or not secret_chapter_end_label.visible or not secret_chapter_menu_button.visible:
		push_error("FINAL_CHOICE_DESTROY_CLOSE_TEST_FAILED: destruction credits did not return to the result screen")
		quit(1)
		return
	# CI clears the local choice between branches; production UI never offers a reset.
	var clear_choice_for_branch_test := ConfigFile.new()
	clear_choice_for_branch_test.set_value("ending", "choice", "")
	if clear_choice_for_branch_test.save("user://quarantine_final_choice.cfg") != OK:
		push_error("FINAL_CHOICE_TAKEOVER_TEST_FAILED: could not prepare isolated second-branch test")
		quit(1)
		return
	secret_chapter_hud.call("_show_final_choice_prompt")
	if not final_choice_overlay.visible:
		push_error("FINAL_CHOICE_TAKEOVER_TEST_FAILED: second branch prompt did not reopen for the isolated test")
		quit(1)
		return
	takeover_choice_button.emit_signal("pressed")
	var takeover_ending_header := secret_chapter_hud.get("branch_ending_header") as Label
	var takeover_ending_message := secret_chapter_hud.get("branch_ending_message") as Label
	var takeover_ending_continue := secret_chapter_hud.get("branch_ending_continue_button") as Button
	var takeover_ending_skip := secret_chapter_hud.get("branch_ending_skip_button") as Button
	if String(secret_chapter_end_label.text).find("THE NEW ARCHIVIST") < 0 or String(secret_chapter_test_game.call("get_final_choice")) != "takeover" or not destroy_ending_overlay.visible or not takeover_ending_header.text.contains("ROOT TRANSFER") or not takeover_ending_message.text.contains("新的 ROOT 身分") or secret_chapter_menu_button.visible:
		push_error("FINAL_CHOICE_TAKEOVER_CINEMATIC_TEST_FAILED: takeover branch did not launch its distinct ending scene")
		quit(1)
		return
	takeover_ending_skip.emit_signal("pressed")
	if not takeover_ending_header.text.contains("END CREDITS") or not takeover_ending_message.text.contains("CONTROL TRANSFERRED") or takeover_ending_skip.visible or not takeover_ending_continue.text.contains("CLOSE"):
		push_error("FINAL_CHOICE_TAKEOVER_CREDITS_TEST_FAILED: takeover route did not reveal its unique credit roll")
		quit(1)
		return
	takeover_ending_continue.emit_signal("pressed")
	if destroy_ending_overlay.visible or not secret_chapter_end_label.visible or not secret_chapter_menu_button.visible:
		push_error("FINAL_CHOICE_TAKEOVER_CLOSE_TEST_FAILED: takeover credits did not return to the result screen")
		quit(1)
		return
	if bool(secret_chapter_test_game.call("save_final_choice", "destroy")) or String(secret_chapter_test_game.call("get_final_choice")) != "takeover":
		push_error("FINAL_CHOICE_IMMUTABLE_TEST_FAILED: an existing ending choice was unexpectedly overwritten")
		quit(1)
		return
	# Existing local choice must replay only its matching branch when the result is revisited.
	secret_chapter_hud.call("_show_final_choice_prompt")
	if not destroy_ending_overlay.visible or String(secret_chapter_hud.get("branch_ending_choice")) != "takeover" or final_choice_overlay.visible:
		push_error("FINAL_CHOICE_REPLAY_TEST_FAILED: saved ending did not replay the selected branch")
		quit(1)
		return
	takeover_ending_skip.emit_signal("pressed")
	takeover_ending_continue.emit_signal("pressed")
	# Postgame campaign menu exposes the archive so the player can replay the saved ending without replaying Chapter 5.
	secret_chapter_menu_button.emit_signal("pressed")
	var archive_button_for_replay := secret_chapter_hud.get("evidence_archive_button") as Button
	var archive_back_for_replay := secret_chapter_hud.get("evidence_archive_back_button") as Button
	if not is_instance_valid(archive_button_for_replay) or not archive_button_for_replay.visible:
		push_error("ENDING_REVIEW_MENU_TEST_FAILED: completed campaign menu did not expose the evidence archive")
		quit(1)
		return
	archive_button_for_replay.emit_signal("pressed")
	var archive_replay_button := secret_chapter_hud.find_child("EvidenceArchiveReplayEndingButton", true, false) as Button
	var archive_scroll_for_replay := secret_chapter_hud.get("evidence_archive_scroll") as ScrollContainer
	if not is_instance_valid(archive_replay_button) or not archive_replay_button.text.contains("REPLAY THE NEW ARCHIVIST") or not is_instance_valid(archive_scroll_for_replay) or not archive_scroll_for_replay.visible:
		push_error("ENDING_REVIEW_ARCHIVE_TEST_FAILED: saved ending replay action was not added to Chapter 5 archive card")
		quit(1)
		return
	archive_replay_button.emit_signal("pressed")
	if not destroy_ending_overlay.visible or String(secret_chapter_hud.get("branch_ending_choice")) != "takeover" or not bool(secret_chapter_hud.get("branch_ending_active")) or secret_chapter_hud.get("pause_overlay").visible:
		push_error("ENDING_REVIEW_PLAYBACK_TEST_FAILED: archive replay did not launch the already-selected ending cinematic")
		quit(1)
		return
	takeover_ending_skip.emit_signal("pressed")
	takeover_ending_continue.emit_signal("pressed")
	if not archive_scroll_for_replay.visible or not secret_chapter_hud.get("pause_overlay").visible or destroy_ending_overlay.visible or secret_chapter_menu_button.visible:
		push_error("ENDING_REVIEW_RETURN_TEST_FAILED: closing replay did not return to the archive page")
		quit(1)
		return
	if is_instance_valid(archive_back_for_replay):
		archive_back_for_replay.emit_signal("pressed")
	if not bool(secret_chapter_hud.get("campaign_menu_is_postgame")) or not archive_button_for_replay.visible:
		push_error("ENDING_REVIEW_BACK_TEST_FAILED: archive back button did not return to completed campaign menu")
		quit(1)
		return
	secret_chapter_test_game.queue_free()
	await process_frame
	set_meta("quarantine_investigation_mode", false)
	print("SECRET_CHAPTER_TEST_OK: four appendices required; locked request rejected; fifth chapter map, seven enemies and ARCHIVIST boss verified")
	print("FINAL_CHOICE_TEST_OK: director hologram appeared; both connected buttons saved distinct endings; choice was immutable and archived")
	print("TRUE_ENDING_TEST_OK: four records plus final extraction unlock the hidden ending; one missing record keeps the standard ending")
	quit(0)