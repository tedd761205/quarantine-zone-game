extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ENEMY_SCRIPT = preload("res://scripts/infected.gd")
const HUD_SCRIPT = preload("res://scripts/mobile_hud.gd")
const PICKUP_SCRIPT = preload("res://scripts/pickup.gd")
const PAUSE_INPUT_SCRIPT = preload("res://scripts/pause_input.gd")
const AUTOPILOT_DECISION_INTERVAL := 0.10
const AUTOPILOT_NAV_CAMERA_TURN_RATE := 0.36
const AUTOPILOT_COMBAT_CAMERA_TURN_RATE := 0.50
const COMFORT_CAMERA_OFFSET := Vector3(0.36, 2.42, 6.65)
const COMFORT_CAMERA_LOOK_HEIGHT := 1.18
const COMFORT_CAMERA_LOOK_DISTANCE := 22.0
const COMFORT_CAMERA_FOV := 56.0
const CAMERA_SETTINGS_PATH := "user://quarantine_camera_settings.cfg"
const CHAPTER_EVIDENCE_SAVE_PATH := "user://quarantine_evidence.cfg"
const CHAPTER_INVESTIGATION_SAVE_PATH := "user://quarantine_investigation.cfg"
const DEFAULT_CAMERA_DISTANCE := 6.65
const DEFAULT_CAMERA_TURN_SENSITIVITY := 1.0
const DEFAULT_AUTO_TURN_SMOOTHNESS := 0.70
const MIN_CAMERA_DISTANCE := 5.5
const MAX_CAMERA_DISTANCE := 9.0
const AUTOPILOT_NAV_CONTINUITY_WEIGHT := 0.75
const AUTOPILOT_WING_DIVIDER_Z := 1.35
const AUTOPILOT_TARGET_LOS_GRACE := 0.65
const AUTOPILOT_TARGET_MIN_LOCK := 1.35
const AUTOPILOT_TRACE_LIMIT := 500
const GAME_BUILD_ID := "qz-four-chapter-clarity-profile-v8"
const TELEMETRY_ENDPOINT := "https://br-floral-sky-bi7zhi5x-qztelemetry.compute.c-5.ap-southeast-1.aws.neon.tech/ingest"
const TELEMETRY_PUBLIC_KEY := "qz-telemetry-public-ingest-v1"
const TELEMETRY_BATCH_SIZE := 80
const TELEMETRY_QUEUE_LIMIT := 400
const BROWSER_DETAIL_REFRESH_INTERVAL := 0.40
const BROWSER_DETAIL_VISIBLE_RADIUS := 9.5
const BROWSER_LIGHT_REFRESH_INTERVAL := 0.70
const BROWSER_MAX_ACTIVE_POINT_LIGHTS := 1
const BROWSER_3D_RENDER_SCALE := 1.0
const BROWSER_MIN_3D_RENDER_SCALE := 1.0
const BROWSER_MAX_3D_RENDER_SCALE := 1.0
const BROWSER_PERFORMANCE_SAMPLE_INTERVAL := 0.75
const BROWSER_SLOW_FPS_THRESHOLD := 48
const BROWSER_FAST_FPS_THRESHOLD := 58
const BROWSER_RENDER_SCALE_STEP_DOWN := 0.0
const BROWSER_RENDER_SCALE_STEP_UP := 0.0
const BROWSER_FAST_SAMPLES_TO_RECOVER := 8
const BROWSER_IMPORTED_ENVIRONMENT_MODELS: Array[String] = []

var player: CharacterBody3D
var camera: Camera3D
var hud: Control
var remaining_infected: int = 0
var chapter_boss: Node3D
var chapter_boss_active: bool = false
var difficulty_id: int = 0
var game_finished: bool = false
var game_paused: bool = false
var camera_yaw: float = 0.0
var camera_pitch: float = 0.0
var camera_comfort_distance: float = DEFAULT_CAMERA_DISTANCE
var camera_turn_sensitivity: float = DEFAULT_CAMERA_TURN_SENSITIVITY
var camera_auto_turn_smoothness: float = DEFAULT_AUTO_TURN_SMOOTHNESS
var keyboard_move_vector: Vector2 = Vector2.ZERO
var pressed_move_keys: Dictionary = {}
var sprint_pressed: bool = false

var records_gate: StaticBody3D
var exit_gate: StaticBody3D
var exit_area: Area3D
var interaction_points: Array[Dictionary] = []
var last_interaction_prompt: String = ""
var has_access_card: bool = false
var has_emergency_fuse: bool = false
var generator_active: bool = false
var inventory_medkits: int = 0
var inventory_capacity: int = 12
var backpack_open: bool = false
var chapter_id: int = 1
var chapter_evidence_found: bool = false
var investigation_mode: bool = false
var chapter_boss_title: String = "病房統領"
var chapter2_unlocked: bool = false
var chapter3_unlocked: bool = false
var chapter4_unlocked: bool = false
var chapter5_unlocked: bool = false
var chapter_boss_defeated: bool = false
var boss_reward_available: bool = false
var boss_reward_claimed: bool = false
var boss_reward_position: Vector3 = Vector3.ZERO
var chapter_pulse_rifle_pickup: Node3D
var chapter_acid_guard_pickup: Node3D
var architecture_material_cache: Dictionary = {}
var browser_detail_budget_timer: float = 0.0
var browser_detail_nodes: Array[Node3D] = []
var browser_detail_visible_count: int = 0
var browser_light_budget_timer: float = 0.0
var browser_performance_sample_timer: float = 0.0
var browser_slow_fps_samples: int = 0
var browser_fast_fps_samples: int = 0
var browser_active_light_count: int = 0
var autopilot_enabled: bool = false
var autopilot_action_timer: float = 0.0
var autopilot_transition_timer: float = 0.0
var autopilot_chapter_one_won: bool = false
var autopilot_last_finish_victory: bool = false
var autopilot_camera_aim_active: bool = false
var autopilot_camera_aim_point: Vector3 = Vector3.ZERO
var autopilot_path: Array[Vector3] = []
var autopilot_path_index: int = 0
var autopilot_path_goal: Vector3 = Vector3.ZERO
var autopilot_path_retry_timer: float = 0.0
var autopilot_last_steering_direction: Vector3 = Vector3.ZERO
var autopilot_force_repath: bool = false
var autopilot_wall_recovery_active: bool = false
var autopilot_wall_contact_position: Vector3 = Vector3.ZERO
var autopilot_last_wall_stall_notice_msec: int = -10000
var autopilot_stuck_sample_timer: float = 0.0
var autopilot_stuck_duration: float = 0.0
var autopilot_last_sample_position: Vector3 = Vector3.ZERO
var autopilot_has_sampled_position: bool = false
var autopilot_escape_target: Vector3 = Vector3.ZERO
var autopilot_escape_timer: float = 0.0
var autopilot_navigation_shape: CapsuleShape3D
var autopilot_last_goal_distance: float = INF
var autopilot_progress_duration: float = 0.0
var autopilot_combat_target: Node3D
var autopilot_combat_target_lost_sight_timer: float = 0.0
var autopilot_combat_target_lock_timer: float = 0.0
var autopilot_combat_strafe_timer: float = 0.0
var autopilot_route_signature: String = ""
var autopilot_route_waypoint_index: int = -1
var autopilot_combat_strafe_sign: float = 1.0
var autopilot_decision_accumulator: float = 0.0
var autopilot_fire_gate_log_timer: float = 0.0
var autopilot_navigation_hint_accumulator: float = 0.0
var autopilot_trace_lines: Array[String] = []
var autopilot_trace_start_msec: int = 0
var autopilot_trace_move_heartbeat: float = 0.0
var autopilot_trace_last_move_active: bool = false
var autopilot_trace_last_move_target: Vector3 = Vector3.ZERO
var autopilot_trace_last_direct_blocked: bool = false
var autopilot_trace_last_target_id: int = 0
var autopilot_trace_last_objective: String = ""
var telemetry_http_request: HTTPRequest
var telemetry_enabled: bool = false
var telemetry_session_id: String = ""
var telemetry_session_start_msec: int = 0
var telemetry_sequence_no: int = 0
var telemetry_pending_events: Array[Dictionary] = []
var telemetry_send_accumulator: float = 0.0
var telemetry_heartbeat_accumulator: float = 0.0
var telemetry_game_tick_accumulator: float = 0.0
var telemetry_game_tick_counter: int = 0
var telemetry_inflight_count: int = 0
var telemetry_dropped_events: int = 0
var telemetry_last_frame_usec: int = 0
var telemetry_last_frame_gap_ms: float = 0.0
var telemetry_last_error: String = ""
var runtime_profile_samples: Dictionary = {}
var browser_startup_checkpoint: String = ""
var browser_startup_checkpoint_usec: int = 0

func _is_browser_runtime() -> bool:
	return OS.has_feature("web") or bool(get_tree().get_meta("quarantine_force_browser_profile", false))


func _apply_browser_render_profile() -> void:
	if not _is_browser_runtime():
		return
	# Keep the browser build lean, but restore the atmospheric layers that make
	# an enclosed horror scene feel dimensional instead of flat and brightly lit.
	var world_environment: WorldEnvironment
	var sun_light: DirectionalLight3D
	for child in get_children():
		if child is WorldEnvironment:
			world_environment = child as WorldEnvironment
		elif child is DirectionalLight3D:
			sun_light = child as DirectionalLight3D
	if is_instance_valid(world_environment) and is_instance_valid(world_environment.environment):
		var environment := world_environment.environment
		environment.glow_enabled = false
		environment.glow_intensity = 0.0
		environment.glow_bloom = 0.0
		environment.fog_enabled = true
		environment.ambient_light_energy = minf(environment.ambient_light_energy, 1.0)
	if is_instance_valid(sun_light):
		# On browser hardware, real-time directional shadows can halve the
		# frame rate during scene startup and movement. Keep local contrast,
		# textured surfaces and fog; use a stable shadow-free Web profile.
		sun_light.shadow_enabled = false
	Engine.max_fps = 60
	var browser_viewport := get_viewport()
	browser_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	browser_viewport.scaling_3d_scale = BROWSER_3D_RENDER_SCALE
	_cache_browser_detail_nodes()
	var active_lights := _update_browser_light_budget(0.0, true)
	var visible_details := _update_browser_detail_visibility(0.0, true)
	print("[BROWSER_RENDER_PROFILE] glow=false fog=true native_scale=%.2f imported_props=0 directional_shadows=false point_lights=%d details_visible=%d/%d max_fps=60" % [
		BROWSER_3D_RENDER_SCALE,
		active_lights, visible_details, get_tree().get_nodes_in_group("environment_detail").size()
	])


func _update_browser_performance_budget(_delta: float) -> void:
	if not _is_browser_runtime():
		return
	# Keep the 3D image at native resolution. Reducing the viewport to 0.78x
	# softened the whole scene but did not remove the main-thread frame stalls.
	var viewport := get_viewport()
	if not is_equal_approx(viewport.scaling_3d_scale, BROWSER_3D_RENDER_SCALE):
		viewport.scaling_3d_scale = BROWSER_3D_RENDER_SCALE
		print("[BROWSER_RENDER_CLARITY] restored_native_3d_scale=%.2f fps=%d" % [
			BROWSER_3D_RENDER_SCALE, Engine.get_frames_per_second()
		])


func _update_browser_light_budget(_delta: float, _force: bool = false) -> int:
	# Enable only the two nearest small-range lights; the player therefore moves
	# through pools of local light without enabling every fixture at once.
	if not is_instance_valid(player):
		return 0
	var selected_lights: Array[OmniLight3D] = []
	for node in get_tree().get_nodes_in_group("emergency_lights"):
		var point_light := node as OmniLight3D
		if not is_instance_valid(point_light):
			continue
		point_light.visible = false
		point_light.shadow_enabled = false
		var distance_squared := player.global_position.distance_squared_to(point_light.global_position)
		if selected_lights.size() < BROWSER_MAX_ACTIVE_POINT_LIGHTS:
			selected_lights.append(point_light)
			continue
		var farthest_index := 0
		var farthest_distance := player.global_position.distance_squared_to(selected_lights[0].global_position)
		for index in range(1, selected_lights.size()):
			var candidate_distance := player.global_position.distance_squared_to(selected_lights[index].global_position)
			if candidate_distance > farthest_distance:
				farthest_distance = candidate_distance
				farthest_index = index
		if distance_squared < farthest_distance:
			selected_lights[farthest_index] = point_light
	for point_light in selected_lights:
		point_light.visible = true
	browser_active_light_count = selected_lights.size()
	return browser_active_light_count


func _cache_browser_detail_nodes() -> void:
	browser_detail_nodes.clear()
	for node in get_tree().get_nodes_in_group("environment_detail"):
		var detail := node as Node3D
		if is_instance_valid(detail):
			browser_detail_nodes.append(detail)


func _update_browser_detail_visibility(delta: float, force: bool = false) -> int:
	if not _is_browser_runtime() or not is_instance_valid(player):
		return 0
	browser_detail_budget_timer += delta
	if not force and browser_detail_budget_timer < BROWSER_DETAIL_REFRESH_INTERVAL:
		return browser_detail_visible_count
	browser_detail_budget_timer = 0.0
	if browser_detail_nodes.is_empty():
		_cache_browser_detail_nodes()
	var visible_count := 0
	for detail in browser_detail_nodes:
		if not is_instance_valid(detail):
			continue
		var detail_delta := detail.global_position - player.global_position
		detail_delta.y = 0.0
		var was_visible := detail.visible
		var visibility_radius := BROWSER_DETAIL_VISIBLE_RADIUS + (1.5 if was_visible else 0.0)
		var should_be_visible := detail_delta.length_squared() <= visibility_radius * visibility_radius
		if detail.visible != should_be_visible:
			detail.visible = should_be_visible
		if should_be_visible:
			visible_count += 1
	browser_detail_visible_count = visible_count
	return visible_count


func set_browser_startup_checkpoint(stage: String) -> void:
	if not OS.has_feature("web"):
		return
	var now_usec := Time.get_ticks_usec()
	var completed_stage := browser_startup_checkpoint
	var duration_ms := 0.0
	if not completed_stage.is_empty() and browser_startup_checkpoint_usec > 0:
		duration_ms = float(now_usec - browser_startup_checkpoint_usec) / 1000.0
	browser_startup_checkpoint = stage
	browser_startup_checkpoint_usec = now_usec
	var stage_literal := JSON.stringify(stage)
	var completed_stage_literal := JSON.stringify(completed_stage)
	var duration_literal := JSON.stringify(duration_ms)
	JavaScriptBridge.eval(
		"window.QZDiag && window.QZDiag.checkpoint(%s, %s, %s)" % [
			stage_literal, completed_stage_literal, duration_literal
		],
		true
	)


func _ready() -> void:
	set_browser_startup_checkpoint("game._ready:initial_state")
	chapter_id = clampi(int(get_tree().get_meta("quarantine_chapter", 1)), 1, 5)
	investigation_mode = bool(get_tree().get_meta("quarantine_investigation_mode", false))
	get_tree().set_meta("quarantine_investigation_mode", investigation_mode)
	chapter_evidence_found = _load_chapter_evidence_found(chapter_id)
	if investigation_mode:
		has_access_card = true
		generator_active = true
	chapter_boss_title = _get_chapter_boss_title()
	_refresh_campaign_unlocks()
	get_tree().set_meta("quarantine_chapter", chapter_id)
	difficulty_id = clampi(int(get_tree().get_meta("quarantine_difficulty", 0)), 0, 2)
	get_tree().set_meta("quarantine_difficulty", difficulty_id)
	_load_camera_comfort_settings()
	_setup_input_actions()
	_create_pause_input_router()
	set_browser_startup_checkpoint("game._ready:build_environment:start")
	_build_environment()
	set_browser_startup_checkpoint("game._ready:build_environment:complete")
	set_browser_startup_checkpoint("game._ready:build_chapter_layout:start")
	_build_chapter_layout()
	set_browser_startup_checkpoint("game._ready:build_chapter_layout:complete")
	set_browser_startup_checkpoint("game._ready:spawn_player:start")
	_spawn_player()
	set_browser_startup_checkpoint("game._ready:spawn_player:complete")
	_spawn_camera()
	set_browser_startup_checkpoint("game._ready:spawn_infected:start")
	_spawn_infected()
	set_browser_startup_checkpoint("game._ready:spawn_infected:complete")
	set_browser_startup_checkpoint("game._ready:spawn_pickups:start")
	_spawn_pickups()
	set_browser_startup_checkpoint("game._ready:spawn_pickups:complete")
	set_browser_startup_checkpoint("game._ready:spawn_story_items:start")
	_spawn_story_items()
	set_browser_startup_checkpoint("game._ready:spawn_story_items:complete")
	if not investigation_mode:
		_spawn_exit()
	set_browser_startup_checkpoint("game._ready:spawn_hud:start")
	_spawn_hud()
	set_browser_startup_checkpoint("game._ready:spawn_hud:complete")
	_setup_remote_telemetry()
	_telemetry_start_session()
	if _is_browser_runtime():
		_apply_browser_render_profile()
	_update_hud()
	if investigation_mode:
		_set_feedback("調查回訪模式：感染者已撤離，探索本章並尋找新增的調查附錄。靠近發光資料按 E", 7.0)
	else:
		match chapter_id:
			1:
				_set_feedback("沿走廊前往 TRIAGE、RECORDS；支線補給區另有機密紀錄。靠近發光物件按 E", 6.5)
			2:
				_set_feedback("前往 SECURITY、CRYO 搜尋淨化控制權；樣本庫支線藏有研究紀錄", 5.0)
			3:
				_set_feedback("解除月台封鎖；維修區另有站務調度紀錄可供回收", 5.0)
			4:
				_set_feedback("啟動地表撤離閘門；野戰補給區藏有指揮紀錄", 5.0)
			5:
				_set_feedback("你已進入研究主管的秘密設施。取得身分金鑰與電源核心，解除 ARCHIVIST 封存。", 6.5)
	autopilot_enabled = bool(get_tree().get_meta("quarantine_autopilot", false))
	if autopilot_enabled:
		_start_autopilot_runtime()
	set_browser_startup_checkpoint("game._ready:complete")

func _process(_delta: float) -> void:
	var game_process_started_usec := Time.get_ticks_usec() if telemetry_enabled else 0
	# A real Godot frame pulse is sent separately from the browser's own timer.
	# The Worker can therefore tell a stopped game loop from a responsive browser.
	if telemetry_enabled and OS.has_feature("web"):
		telemetry_game_tick_accumulator += _delta
		if telemetry_game_tick_accumulator >= 1.0:
			telemetry_game_tick_accumulator = fmod(telemetry_game_tick_accumulator, 1.0)
			telemetry_game_tick_counter += 1
			var game_tick_fps := Engine.get_frames_per_second()
			var game_tick_script := "window.QZDiag && window.QZDiag.gameTick(%d, %d)" % [telemetry_game_tick_counter, game_tick_fps]
			JavaScriptBridge.eval(game_tick_script, true)
	_telemetry_process(_delta)
	if game_paused:
		_record_runtime_profile_segment("game_process", game_process_started_usec)
		return
	var camera_update_started_usec := Time.get_ticks_usec() if telemetry_enabled else 0
	_normalize_camera_yaw()
	_update_cinematic_camera(_delta)
	_record_runtime_profile_segment("camera_process", camera_update_started_usec)

	if _is_browser_runtime():
		var browser_budget_started_usec := Time.get_ticks_usec() if telemetry_enabled else 0
		_update_browser_detail_visibility(_delta)
		_update_browser_performance_budget(_delta)
		browser_light_budget_timer += _delta
		if browser_light_budget_timer >= BROWSER_LIGHT_REFRESH_INTERVAL:
			browser_light_budget_timer = 0.0
			_update_browser_light_budget(_delta)
		_record_runtime_profile_segment("browser_scene_budget", browser_budget_started_usec)
	var autopilot_started_usec := Time.get_ticks_usec() if telemetry_enabled else 0
	_update_autopilot(_delta)
	_record_runtime_profile_segment("autopilot_process", autopilot_started_usec)
	autopilot_navigation_hint_accumulator += _delta
	if autopilot_navigation_hint_accumulator >= 0.10:
		autopilot_navigation_hint_accumulator = 0.0
		var navigation_hint_started_usec := Time.get_ticks_usec() if telemetry_enabled else 0
		_update_navigation_hint()
		_record_runtime_profile_segment("navigation_hint", navigation_hint_started_usec)
	var interaction_scan_started_usec := Time.get_ticks_usec() if telemetry_enabled else 0
	var next_prompt := ""
	var nearest_index := _nearest_interaction_index(3.1)
	if nearest_index >= 0:
		next_prompt = "E / USE   " + String(interaction_points[nearest_index]["prompt"])
	if next_prompt != last_interaction_prompt:
		last_interaction_prompt = next_prompt
		if is_instance_valid(hud):
			hud.call("set_interaction_prompt", next_prompt)
	_record_runtime_profile_segment("interaction_scan", interaction_scan_started_usec)

	# Do not rely only on Area3D.body_entered: the player may already be standing
	# in the extraction zone when the final objective is completed.
	if not game_finished and generator_active and remaining_infected <= 0 and _player_inside_extraction_zone():
		_finish_game(true, true)
		_record_runtime_profile_segment("game_process", game_process_started_usec)
		return
	_record_runtime_profile_segment("game_process", game_process_started_usec)

func _input(event: InputEvent) -> void:
	# Keyboard shortcuts are handled during _input. World mouse clicks are
	# deliberately left for Player._unhandled_input so GUI buttons can consume
	# their clicks before a gameplay shot is considered.
	if event is InputEventKey and event.pressed and not event.echo:
		var jump_key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if jump_key == KEY_SPACE:
			request_player_jump()
			get_viewport().set_input_as_handled()
	if event is InputEventKey:
		var key_code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key_code == KEY_SHIFT:
			sprint_pressed = event.pressed
		if event.pressed and not event.echo and key_code == KEY_TAB:
			toggle_backpack()
			get_viewport().set_input_as_handled()
		elif event.pressed and not event.echo and key_code == KEY_H:
			use_inventory_item("medkit")
			get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and key_code == KEY_1:
			request_weapon_switch("shotgun")
			get_viewport().set_input_as_handled()
		elif event.pressed and not event.echo and key_code == KEY_2:
			request_weapon_switch("pistol")
			get_viewport().set_input_as_handled()
		elif event.pressed and not event.echo and key_code == KEY_3:
			request_weapon_switch("knife")
			get_viewport().set_input_as_handled()
		elif event.pressed and not event.echo and key_code == KEY_4:
			request_weapon_switch("pulse_rifle")
			get_viewport().set_input_as_handled()
		elif event.pressed and not event.echo and key_code == KEY_Q:
			cycle_weapon()
			get_viewport().set_input_as_handled()
		if key_code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
			if event.pressed:
				pressed_move_keys[key_code] = true
			else:
				pressed_move_keys.erase(key_code)
			_refresh_keyboard_move_vector()
		if event.pressed and not event.echo and key_code == KEY_E:
			request_interact()
			get_viewport().set_input_as_handled()


func _create_pause_input_router() -> void:
	var router := Node.new()
	router.name = "PauseInputRouter"
	router.set_script(PAUSE_INPUT_SCRIPT)
	router.set("game_manager", self)
	# This one child remains active while the gameplay tree is paused.
	# All gameplay nodes continue to inherit the normal PAUSABLE mode.
	router.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(router)

func _refresh_keyboard_move_vector() -> void:
	var x := 0.0
	var y := 0.0
	if pressed_move_keys.has(KEY_A) or pressed_move_keys.has(KEY_LEFT):
		x -= 1.0
	if pressed_move_keys.has(KEY_D) or pressed_move_keys.has(KEY_RIGHT):
		x += 1.0
	if pressed_move_keys.has(KEY_W) or pressed_move_keys.has(KEY_UP):
		y -= 1.0
	if pressed_move_keys.has(KEY_S) or pressed_move_keys.has(KEY_DOWN):
		y += 1.0
	keyboard_move_vector = Vector2(x, y).limit_length(1.0)

func get_keyboard_move_vector() -> Vector2:
	return keyboard_move_vector

func is_sprint_pressed() -> bool:
	return sprint_pressed


func request_player_jump() -> void:
	if game_paused or game_finished or autopilot_enabled:
		return
	if is_instance_valid(player) and player.has_method("request_jump"):
		player.call("request_jump")


func request_player_dodge() -> void:
	if game_paused or game_finished or autopilot_enabled:
		return
	if is_instance_valid(player) and player.has_method("request_dodge"):
		player.call("request_dodge")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		pressed_move_keys.clear()
		keyboard_move_vector = Vector2.ZERO
		sprint_pressed = false
		Input.action_release("crouch")

func _normalize_camera_yaw() -> void:
	# Defensive per-frame normalization also repairs stale or externally altered state.
	if not is_finite(camera_yaw):
		camera_yaw = 0.0
	else:
		camera_yaw = wrapf(camera_yaw, -PI, PI)


func _apply_camera_motion(relative_motion: Vector2) -> void:
	# Dragging the mouse right turns the view and the character's forward
	# movement basis to the right (positive yaw). Sensitivity is user-adjustable.
	camera_yaw = wrapf(camera_yaw + relative_motion.x * 0.0026 * camera_turn_sensitivity, -PI, PI)
	camera_pitch = clampf(camera_pitch - relative_motion.y * 0.0011 * camera_turn_sensitivity, -0.035, 0.08)


func _load_camera_comfort_settings() -> void:
	var settings := ConfigFile.new()
	var load_error := settings.load(CAMERA_SETTINGS_PATH)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_warning("Unable to load camera comfort settings: %s" % error_string(load_error))
		return
	camera_comfort_distance = clampf(float(settings.get_value("camera", "distance", DEFAULT_CAMERA_DISTANCE)), MIN_CAMERA_DISTANCE, MAX_CAMERA_DISTANCE)
	camera_turn_sensitivity = clampf(float(settings.get_value("camera", "turn_sensitivity", DEFAULT_CAMERA_TURN_SENSITIVITY)), 0.50, 1.50)
	camera_auto_turn_smoothness = clampf(float(settings.get_value("camera", "auto_turn_smoothness", DEFAULT_AUTO_TURN_SMOOTHNESS)), 0.0, 1.0)


func _save_camera_comfort_settings() -> void:
	var settings := ConfigFile.new()
	settings.set_value("camera", "distance", camera_comfort_distance)
	settings.set_value("camera", "turn_sensitivity", camera_turn_sensitivity)
	settings.set_value("camera", "auto_turn_smoothness", camera_auto_turn_smoothness)
	var save_error := settings.save(CAMERA_SETTINGS_PATH)
	if save_error != OK:
		push_warning("Unable to save camera comfort settings: %s" % error_string(save_error))


func set_camera_comfort_distance(value: float) -> void:
	camera_comfort_distance = clampf(value, MIN_CAMERA_DISTANCE, MAX_CAMERA_DISTANCE)
	_save_camera_comfort_settings()
	if is_instance_valid(camera):
		_update_cinematic_camera(0.0)


func set_camera_turn_sensitivity(value: float) -> void:
	camera_turn_sensitivity = clampf(value, 0.50, 1.50)
	_save_camera_comfort_settings()


func set_camera_auto_turn_smoothness(value: float) -> void:
	camera_auto_turn_smoothness = clampf(value, 0.0, 1.0)
	_save_camera_comfort_settings()


func reset_camera_comfort_settings() -> void:
	camera_comfort_distance = DEFAULT_CAMERA_DISTANCE
	camera_turn_sensitivity = DEFAULT_CAMERA_TURN_SENSITIVITY
	camera_auto_turn_smoothness = DEFAULT_AUTO_TURN_SMOOTHNESS
	_save_camera_comfort_settings()
	if is_instance_valid(camera):
		_update_cinematic_camera(0.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_apply_camera_motion(event.relative)
	if event is InputEventKey and event.pressed and not event.echo:
		var key_code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key_code == KEY_R:
			request_player_reload()
			get_viewport().set_input_as_handled()
		elif game_finished and key_code == KEY_ENTER:
			get_tree().reload_current_scene()

func request_player_fire(source: String = "unknown", autopilot_authorized: bool = false) -> void:
	var weapon := String(player.get("current_weapon")) if is_instance_valid(player) else "unknown"
	var shots_before := int(player.get("shots_fired")) if is_instance_valid(player) else 0
	var shots_after := shots_before
	var ammo_before := int(player.call("get_active_ammo")) if is_instance_valid(player) and player.has_method("get_active_ammo") else -1
	var ammo_after := ammo_before
	var cooldown_before := float(player.get("fire_cooldown")) if is_instance_valid(player) else -1.0
	var reloading := bool(player.get("is_reloading")) if is_instance_valid(player) else false
	var switching := bool(player.get("is_switching_weapon")) if is_instance_valid(player) else false
	var result := "no_player"

	if game_finished:
		result = "game_finished"
	elif game_paused:
		result = "game_paused"
	elif autopilot_enabled and not autopilot_authorized:
		result = "autopilot_owns_controls"
	elif not is_instance_valid(player) or not player.has_method("request_fire"):
		result = "no_player"
	elif reloading:
		result = "reloading"
	elif switching:
		result = "switching_weapon"
	elif cooldown_before > 0.001:
		result = "fire_cooldown"
	else:
		player.call("request_fire")
		shots_after = int(player.get("shots_fired"))
		ammo_after = int(player.call("get_active_ammo")) if player.has_method("get_active_ammo") else ammo_before
		if shots_after > shots_before:
			result = "fired"
		elif weapon == "knife":
			result = "melee_attempt"
		elif ammo_before <= 0:
			result = "empty_ammo"
		else:
			result = "request_reached_player_without_shot"

	if telemetry_enabled:
		_telemetry_enqueue_event("PLAYER_FIRE_REQUEST", _telemetry_elapsed_msec(), {
			"build_id": GAME_BUILD_ID,
			"source": source,
			"result": result,
			"weapon": weapon,
			"shots_before": shots_before,
			"shots_after": shots_after,
			"ammo_before": ammo_before,
			"ammo_after": ammo_after,
			"cooldown_before": cooldown_before,
			"reloading": reloading,
			"switching_weapon": switching,
			"autopilot_enabled": autopilot_enabled,
			"game_paused": game_paused
		})

	if result == "fire_cooldown":
		_set_feedback("射擊冷卻中，請稍候", 0.55)
	elif result == "reloading":
		_set_feedback("正在換彈，完成後即可射擊", 0.75)
	elif result == "switching_weapon":
		_set_feedback("武器切換中，請稍候", 0.55)
	elif result == "empty_ammo":
		_set_feedback("沒有子彈 — 按 R 換彈", 1.2)


func _telemetry_elapsed_msec() -> int:
	if telemetry_session_start_msec <= 0:
		return 0
	return maxi(0, Time.get_ticks_msec() - telemetry_session_start_msec)


func request_player_reload() -> void:
	if not game_finished and not game_paused and is_instance_valid(player):
		player.call("reload_weapon")

func cycle_weapon() -> void:
	if not is_instance_valid(player):
		return
	var weapon_order: Array[String] = ["shotgun", "pistol", "knife"]
	if bool(player.get("has_pulse_rifle")):
		weapon_order.append("pulse_rifle")
	var current_index := weapon_order.find(String(player.get("current_weapon")))
	request_weapon_switch(weapon_order[(current_index + 1) % weapon_order.size()])

func request_weapon_switch(weapon_id: String) -> void:
	if game_finished or game_paused or not is_instance_valid(player) or not player.has_method("switch_weapon"):
		return
	player.call("switch_weapon", weapon_id)
	if backpack_open:
		toggle_backpack()


func toggle_pause() -> void:
	if game_finished:
		return
	set_game_paused(not game_paused)

func set_game_paused(value: bool) -> void:
	if value and game_finished:
		return
	if game_paused == value:
		return
	game_paused = value
	if value:
		pressed_move_keys.clear()
		keyboard_move_vector = Vector2.ZERO
		sprint_pressed = false
		for action in ["move_left", "move_right", "move_forward", "move_back", "fire", "reload"]:
			Input.action_release(action)
	get_tree().paused = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(hud):
		hud.call("set_pause_menu_visible", value)

func restart_chapter() -> void:
	get_tree().set_meta("quarantine_difficulty", difficulty_id)
	get_tree().set_meta("quarantine_chapter", chapter_id)
	get_tree().set_meta("quarantine_investigation_mode", investigation_mode)
	game_paused = false
	get_tree().paused = false
	get_tree().reload_current_scene()

func _load_chapter2_unlocked() -> bool:
	return _load_chapter_unlocked(2)
func _save_chapter2_unlocked() -> void:
	_save_chapter_unlocked(2)

func _load_chapter_unlocked(chapter: int) -> bool:
	var progress := ConfigFile.new()
	var load_error := progress.load("user://quarantine_progress.cfg")
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		return false
	return bool(progress.get_value("campaign", "chapter_%d_unlocked" % chapter, false))

func _refresh_campaign_unlocks() -> void:
	chapter2_unlocked = _load_chapter_unlocked(2)
	chapter3_unlocked = chapter2_unlocked and _load_chapter_unlocked(3)
	chapter4_unlocked = chapter3_unlocked and _load_chapter_unlocked(4)
	chapter5_unlocked = has_all_chapter_investigation_records()

func _save_chapter_unlocked(chapter: int) -> void:
	if chapter < 2 or chapter > 4:
		return
	var progress := ConfigFile.new()
	progress.load("user://quarantine_progress.cfg")
	for unlocked_chapter in range(2, chapter + 1):
		progress.set_value("campaign", "chapter_%d_unlocked" % unlocked_chapter, true)
	var save_error := progress.save("user://quarantine_progress.cfg")
	if save_error != OK:
		push_warning("Unable to save chapter unlock progress: %s" % error_string(save_error))
	_refresh_campaign_unlocks()

func _get_chapter_boss_title() -> String:
	match chapter_id:
		1:
			return "病房統領"
		2:
			return "實驗體 Ω"
		3:
			return "地鐵站暴君"
		4:
			return "地表變異體 Ω-Prime"
		_:
			return "ARCHIVIST 核心守衛"
func toggle_autopilot() -> void:
	if autopilot_enabled:
		_stop_autopilot_demo("自動演示已停止，可接手操作")
	else:
		start_autopilot_demo()

func start_autopilot_demo() -> void:
	# Start on the existing scene. Rebuilding main.tscn from a Web button click
	# re-creates the full 3D world and can stall or corrupt the browser canvas.
	if autopilot_enabled:
		return
	if game_finished:
		if is_instance_valid(hud):
			hud.call("set_autopilot_state", false, "AUTO DEMO: RESTART CHAPTER FIRST")
		return
	var scene_tree := get_tree()
	scene_tree.set_meta("quarantine_autopilot", true)
	scene_tree.paused = false
	game_paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_start_autopilot_runtime()

func _start_autopilot_runtime() -> void:
	autopilot_enabled = true
	autopilot_navigation_shape = CapsuleShape3D.new()
	autopilot_navigation_shape.radius = 0.31
	autopilot_navigation_shape.height = 1.72
	autopilot_path.clear()
	autopilot_path_index = 0
	autopilot_path_goal = Vector3.ZERO
	autopilot_path_retry_timer = 0.0
	autopilot_last_steering_direction = Vector3.ZERO
	autopilot_force_repath = false
	autopilot_wall_recovery_active = false
	autopilot_wall_contact_position = Vector3.ZERO
	autopilot_last_wall_stall_notice_msec = -10000
	autopilot_stuck_sample_timer = 0.0
	autopilot_stuck_duration = 0.0
	autopilot_has_sampled_position = false
	autopilot_escape_target = Vector3.ZERO
	autopilot_escape_timer = 0.0
	autopilot_last_goal_distance = INF
	autopilot_progress_duration = 0.0
	autopilot_combat_target = null
	autopilot_combat_target_lost_sight_timer = 0.0
	autopilot_combat_target_lock_timer = 0.0
	autopilot_combat_strafe_timer = 0.0
	autopilot_route_signature = ""
	autopilot_route_waypoint_index = -1
	autopilot_combat_strafe_sign = 1.0
	autopilot_action_timer = 0.0
	autopilot_transition_timer = 0.0
	autopilot_chapter_one_won = false
	autopilot_last_finish_victory = false
	autopilot_camera_aim_active = false
	pressed_move_keys.clear()
	keyboard_move_vector = Vector2.ZERO
	sprint_pressed = false
	autopilot_decision_accumulator = 0.0
	autopilot_navigation_hint_accumulator = 0.0
	autopilot_trace_lines.clear()
	autopilot_trace_start_msec = Time.get_ticks_msec()
	if telemetry_session_id.is_empty():
		_telemetry_start_session()
	autopilot_trace_move_heartbeat = 0.0
	autopilot_trace_last_move_active = false
	autopilot_trace_last_move_target = Vector3.ZERO
	autopilot_trace_last_direct_blocked = false
	autopilot_trace_last_target_id = 0
	autopilot_trace_last_objective = ""
	if is_instance_valid(hud):
		hud.call("set_autopilot_state", true, "自動演示啟動：正在執行第一章")
		if hud.has_method("set_autopilot_log_text"):
			hud.call("set_autopilot_log_text", "")
	_set_feedback("自動通關演示已啟動：角色將自行移動、互動與戰鬥", 4.0)
	_autopilot_log("START", "trace enabled; decision_rate=10Hz; chapter=1")

func _stop_autopilot_demo(status_text: String) -> void:
	_autopilot_log("STOP", status_text)
	autopilot_enabled = false
	_telemetry_send_pending()
	autopilot_camera_aim_active = false
	autopilot_chapter_one_won = false
	autopilot_wall_recovery_active = false
	get_tree().set_meta("quarantine_autopilot", false)
	pressed_move_keys.clear()
	keyboard_move_vector = Vector2.ZERO
	sprint_pressed = false
	if is_instance_valid(hud):
		hud.call("set_autopilot_state", false, status_text)
	if not game_finished:
		_set_feedback(status_text, 3.0)

func _autopilot_update_status(_status_text: String) -> void:
	if is_instance_valid(hud):
		hud.call("set_autopilot_state", true, "AUTO DEMO: RUNNING")


func _autopilot_log(event_name: String, details: String = "") -> void:
	if not autopilot_enabled:
		return
	var elapsed := float(Time.get_ticks_msec() - autopilot_trace_start_msec) / 1000.0
	var player_position := player.global_position if is_instance_valid(player) else Vector3.ZERO
	var speed := Vector2(player.velocity.x, player.velocity.z).length() if is_instance_valid(player) else 0.0
	var move_text := "(%.2f,%.2f)" % [keyboard_move_vector.x, keyboard_move_vector.y]
	var weapon_text := String(player.get("current_weapon")) if is_instance_valid(player) else "-"
	var ammo_text := str(player.call("get_active_ammo")) if is_instance_valid(player) and player.has_method("get_active_ammo") else "-"
	var line := "%7.2fs | C%d | %-16s | pos(%.2f,%.2f,%.2f) | yaw=%+.2f | speed=%.2f | move=%s | %s/%s | %s" % [
		elapsed, chapter_id, event_name, player_position.x, player_position.y, player_position.z,
		camera_yaw, speed, move_text, weapon_text, ammo_text, details
	]
	autopilot_trace_lines.append(line)
	if autopilot_trace_lines.size() > AUTOPILOT_TRACE_LIMIT:
		autopilot_trace_lines.pop_front()
	# Keep browser consoles responsive. The bounded trace is retained in memory
	# and is assembled only when the user opens or copies the diagnostic panel.
	if telemetry_enabled:
		_telemetry_enqueue_event(event_name, _telemetry_elapsed_msec(), {
			"line": line,
			"chapter": chapter_id,
			"fps": Engine.get_frames_per_second(),
			"position": [player_position.x, player_position.y, player_position.z],
			"yaw": camera_yaw,
			"speed": speed,
			"movement": [keyboard_move_vector.x, keyboard_move_vector.y],
			"weapon": weapon_text
		})
	if not _is_browser_runtime():
		print("[AUTOPILOT_TRACE] " + line)


func get_autopilot_log_text() -> String:
	var state_text := "RUNNING" if autopilot_enabled else "STOPPED"
	var header := "AUTO DEMO | %s | CHAPTER %d | RECORDS %d" % [state_text, chapter_id, autopilot_trace_lines.size()]
	if autopilot_trace_lines.is_empty():
		return header + "\n尚無紀錄。請按「AUTO DEMO」啟動自動演示。"
	return header + "\n" + "\n".join(autopilot_trace_lines)


func _setup_remote_telemetry() -> void:
	telemetry_enabled = _is_browser_runtime()
	if not telemetry_enabled:
		return
	telemetry_http_request = HTTPRequest.new()
	telemetry_http_request.name = "RemoteTelemetryRequest"
	telemetry_http_request.timeout = 8.0
	telemetry_http_request.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(telemetry_http_request)
	telemetry_http_request.request_completed.connect(_on_telemetry_request_completed)
	# The exported web page installs a watchdog Worker outside the Godot main loop.
	# It can report a stalled renderer even when this game's _process() is frozen.
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.QZDiag && window.QZDiag.setGameReady();", true)


func _telemetry_browser_session_id() -> String:
	if not OS.has_feature("web"):
		return ""
	var browser_session_value: Variant = JavaScriptBridge.eval("window.QZDiag ? window.QZDiag.getSessionId() : ''", true)
	if browser_session_value is String:
		return browser_session_value
	return ""


func _telemetry_build_session_id(browser_session_id: String) -> String:
	var scene_nonce := "%d_%08x" % [Time.get_ticks_usec(), randi()]
	if not browser_session_id.is_empty():
		return "%s_c%d_%s" % [browser_session_id, chapter_id, scene_nonce]
	return "qz_c%d_%s" % [chapter_id, scene_nonce]


func _telemetry_start_session() -> void:
	if not telemetry_enabled:
		return
	var browser_session_id := _telemetry_browser_session_id()
	telemetry_session_id = _telemetry_build_session_id(browser_session_id)
	telemetry_session_start_msec = Time.get_ticks_msec()
	telemetry_sequence_no = 0
	telemetry_pending_events.clear()
	telemetry_send_accumulator = 0.0
	telemetry_heartbeat_accumulator = 0.0
	telemetry_inflight_count = 0
	telemetry_dropped_events = 0
	telemetry_last_frame_usec = Time.get_ticks_usec()
	telemetry_last_frame_gap_ms = 0.0
	telemetry_last_error = ""
	_telemetry_enqueue_event("SESSION_START", 0, {
		"chapter": chapter_id,
		"browser_session_id": browser_session_id,
		"fps": Engine.get_frames_per_second(),
		"build_id": GAME_BUILD_ID,
		"line": "Remote telemetry session started | build=" + GAME_BUILD_ID + " | chapter=" + str(chapter_id)
	})


func _telemetry_enqueue_event(event_type: String, elapsed_ms: int, payload: Dictionary) -> void:
	if telemetry_session_id.is_empty():
		return
	telemetry_sequence_no += 1
	if telemetry_pending_events.size() >= TELEMETRY_QUEUE_LIMIT:
		telemetry_pending_events.pop_front()
		telemetry_dropped_events += 1
	var safe_payload := payload.duplicate(true)
	if telemetry_dropped_events > 0:
		safe_payload["dropped_events"] = telemetry_dropped_events
	telemetry_pending_events.append({
		"sequence_no": telemetry_sequence_no,
		"event_type": event_type.substr(0, 48),
		"client_elapsed_ms": maxi(0, elapsed_ms),
		"payload": safe_payload
	})


func _record_runtime_profile_segment(metric_name: String, started_usec: int) -> void:
	if telemetry_enabled and started_usec > 0:
		record_runtime_profile_sample(metric_name, Time.get_ticks_usec() - started_usec)


func record_runtime_profile_sample(metric_name: String, elapsed_usec: int) -> void:
	if not telemetry_enabled or metric_name.is_empty():
		return
	var sample: Dictionary = runtime_profile_samples.get(metric_name, {
		"total_usec": 0,
		"max_usec": 0,
		"sample_count": 0
	})
	var safe_elapsed := maxi(0, elapsed_usec)
	sample["total_usec"] = int(sample["total_usec"]) + safe_elapsed
	sample["max_usec"] = maxi(int(sample["max_usec"]), safe_elapsed)
	sample["sample_count"] = int(sample["sample_count"]) + 1
	runtime_profile_samples[metric_name] = sample


func _consume_runtime_profile_samples() -> Dictionary:
	var metrics: Dictionary = {}
	for metric_name in runtime_profile_samples:
		var sample: Dictionary = runtime_profile_samples[metric_name]
		metrics[metric_name] = {
			"total_ms": float(sample["total_usec"]) / 1000.0,
			"max_ms": float(sample["max_usec"]) / 1000.0,
			"samples": int(sample["sample_count"])
		}
	runtime_profile_samples.clear()
	return metrics


func _get_runtime_performance_snapshot() -> Dictionary:
	# These engine monitors are sampled only when a five-second heartbeat is
	# queued, so diagnostics do not add per-frame work to the Web build.
	return {
		"engine_process_ms": maxf(0.0, float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0),
		"physics_process_ms": maxf(0.0, float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"render_objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"render_primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"script_profile": _consume_runtime_profile_samples()
	}


func _telemetry_process(delta: float) -> void:
	if not telemetry_enabled:
		return
	var now_usec := Time.get_ticks_usec()
	if telemetry_last_frame_usec > 0:
		var frame_gap := float(now_usec - telemetry_last_frame_usec) / 1000.0
		telemetry_last_frame_gap_ms = maxf(telemetry_last_frame_gap_ms, frame_gap)
	telemetry_last_frame_usec = now_usec
	telemetry_heartbeat_accumulator += delta
	if telemetry_heartbeat_accumulator >= 5.0:
		telemetry_heartbeat_accumulator = fmod(telemetry_heartbeat_accumulator, 5.0)
		var runtime_performance := _get_runtime_performance_snapshot()
		var profile_sample := {
			"build_id": GAME_BUILD_ID,
			"schema": 3,
			"chapter": chapter_id,
			"fps": Engine.get_frames_per_second(),
			"engine_process_ms": runtime_performance["engine_process_ms"],
			"physics_process_ms": runtime_performance["physics_process_ms"],
			"draw_calls": runtime_performance["draw_calls"],
			"render_objects": runtime_performance["render_objects"],
			"render_primitives": runtime_performance["render_primitives"],
			"node_count": runtime_performance["node_count"],
			"script_profile": runtime_performance["script_profile"],
			"frame_gap_ms": telemetry_last_frame_gap_ms,
			"render_scale": get_viewport().scaling_3d_scale if _is_browser_runtime() else 1.0,
			"visible_details": browser_detail_visible_count if _is_browser_runtime() else -1,
			"active_point_lights": browser_active_light_count if _is_browser_runtime() else -1,
			"remaining_infected": remaining_infected,
			"autopilot": autopilot_enabled
		}
		_telemetry_enqueue_event("HEARTBEAT", _telemetry_elapsed_msec(), {
			"chapter": chapter_id,
			"fps": Engine.get_frames_per_second(),
			"frame_gap_ms": telemetry_last_frame_gap_ms
		})
		# The telemetry endpoint's legacy HEARTBEAT schema only stores basic
		# timing fields. Store extended profiling in the retained line field.
		_telemetry_enqueue_event("PERF_SAMPLE", _telemetry_elapsed_msec(), {
			"line": JSON.stringify(profile_sample)
		})
		telemetry_last_frame_gap_ms = 0.0
	telemetry_send_accumulator += delta
	if telemetry_send_accumulator >= 1.0:
		telemetry_send_accumulator = fmod(telemetry_send_accumulator, 1.0)
		_telemetry_send_pending()


func _telemetry_send_pending() -> void:
	if not telemetry_enabled or not is_instance_valid(telemetry_http_request):
		return
	if telemetry_inflight_count > 0 or telemetry_pending_events.is_empty():
		return
	var batch: Array[Dictionary] = []
	telemetry_inflight_count = mini(TELEMETRY_BATCH_SIZE, telemetry_pending_events.size())
	for index in range(telemetry_inflight_count):
		batch.append(telemetry_pending_events[index])
	var body := JSON.stringify({"session_id": telemetry_session_id, "events": batch})
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"X-Telemetry-Key: " + TELEMETRY_PUBLIC_KEY
	])
	var error := telemetry_http_request.request(TELEMETRY_ENDPOINT, headers, HTTPClient.METHOD_POST, body)
	if error != OK:
		telemetry_last_error = "request_error_%d" % error
		telemetry_inflight_count = 0


func _on_telemetry_request_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var sent_count := telemetry_inflight_count
	telemetry_inflight_count = 0
	if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
		for _index in range(mini(sent_count, telemetry_pending_events.size())):
			telemetry_pending_events.pop_front()
		telemetry_last_error = ""
		if not telemetry_pending_events.is_empty():
			_telemetry_send_pending()
	else:
		telemetry_last_error = "http_%d_result_%d" % [response_code, result]


func _autopilot_log_motion_heartbeat(delta: float) -> void:
	if keyboard_move_vector.length() <= 0.12:
		autopilot_trace_move_heartbeat = 0.0
		return
	autopilot_trace_move_heartbeat += delta
	if autopilot_trace_move_heartbeat < 1.0:
		return
	autopilot_trace_move_heartbeat = 0.0
	var target_text := "none"
	if autopilot_path_index < autopilot_path.size():
		var point := autopilot_path[autopilot_path_index]
		target_text = "(%.1f,%.1f)" % [point.x, point.z]
	_autopilot_log("MOVE_TICK", "steer=%s path=%d/%d stuck=%.1fs fps=%d" % [
		target_text, autopilot_path_index + 1, autopilot_path.size(), autopilot_stuck_duration,
		Engine.get_frames_per_second()
	])


func _update_autopilot(delta: float) -> void:
	if not autopilot_enabled or game_paused:
		return
	autopilot_decision_accumulator += delta
	if autopilot_decision_accumulator < AUTOPILOT_DECISION_INTERVAL:
		return
	var decision_delta := minf(autopilot_decision_accumulator, 0.25)
	autopilot_decision_accumulator = 0.0
	_autopilot_log_motion_heartbeat(decision_delta)
	if game_finished:
		_autopilot_stop_movement()
		if autopilot_chapter_one_won and chapter_id < 4:
			autopilot_transition_timer += decision_delta
			if autopilot_transition_timer >= 2.8:
				autopilot_chapter_one_won = false
				autopilot_transition_timer = 0.0
				start_next_chapter()
		elif autopilot_last_finish_victory and chapter_id == 4:
			_autopilot_log("COMPLETE", "chapters 1 through 4 cleared")
			autopilot_enabled = false
			_telemetry_send_pending()
			get_tree().set_meta("quarantine_autopilot", false)
			autopilot_camera_aim_active = false
			if is_instance_valid(hud):
				hud.call("set_autopilot_state", false, "四個章節全部完成：CAMPAIGN COMPLETE")
		elif not autopilot_last_finish_victory:
			_stop_autopilot_demo("演示中止：生存者倒下")
		return
	if not is_instance_valid(player):
		return

	# Keep a selected enemy during brief line-of-sight interruptions. Repeatedly
	# swapping targets behind doorframes causes aim oscillation and wasted shots.
	if _autopilot_enemy_is_targetable(autopilot_combat_target):
		autopilot_combat_target_lock_timer += decision_delta
		if not _autopilot_has_clear_shot(autopilot_combat_target):
			autopilot_combat_target_lost_sight_timer += decision_delta
		else:
			autopilot_combat_target_lost_sight_timer = 0.0
	else:
		autopilot_combat_target_lost_sight_timer = 0.0
		autopilot_combat_target_lock_timer = 0.0

	autopilot_action_timer = maxf(0.0, autopilot_action_timer - decision_delta)
	if int(player.get("health")) < 58 and inventory_medkits > 0 and autopilot_action_timer <= 0.0:
		_autopilot_stop_movement()
		use_inventory_item("medkit")
		autopilot_action_timer = 1.0
		_autopilot_update_status("自動演示：使用醫療包恢復生命")
		return

	# Fight back when an infected is already visible nearby, even before the
	# generator objective has formally started the encounter phase.
	var visible_threat := _autopilot_nearest_enemy()
	if is_instance_valid(visible_threat):
		var threat_distance := player.global_position.distance_to(visible_threat.global_position)
		if threat_distance <= 14.0 and _autopilot_has_clear_shot(visible_threat):
			if bool(visible_threat.get("is_boss")) and _autopilot_try_boss_dodge(visible_threat, decision_delta):
				return
			_autopilot_attack_enemy(visible_threat, decision_delta)
			return

	# Collect the two Chapter 2 support items before starting the final encounter.
	var equipment_target := _autopilot_pending_equipment_target()
	if not equipment_target.is_empty():
		_autopilot_run_navigation(equipment_target, decision_delta)
		return

	if generator_active and remaining_infected > 0:
		_autopilot_run_combat(decision_delta)
		return

	# Boss supplies are optional, but collecting them makes the complete run safer.
	if boss_reward_available and not boss_reward_claimed:
		_autopilot_run_navigation({"position": boss_reward_position, "label": "Boss 戰利品"}, decision_delta)
		return

	var target_info := _get_navigation_target()
	if target_info.is_empty():
		_autopilot_stop_movement()
		return
	if generator_active and remaining_infected <= 0:
		if _player_inside_extraction_zone():
			_finish_game(true, true)
			return
		var exit_position: Vector3 = target_info.get("position", Vector3(0.0, 1.0, -21.3))
		var exit_waypoint := _get_autopilot_route_waypoint(player.global_position, exit_position)
		_autopilot_update_status("自動演示：前往撤離點")
		_autopilot_move_toward(exit_waypoint, _autopilot_extraction_stop_distance(), decision_delta)
		return
	_autopilot_run_navigation(target_info, decision_delta)

func _autopilot_pending_equipment_target() -> Dictionary:
	if generator_active or not is_instance_valid(player):
		return {}
	var wanted_equipment := ""
	if has_access_card and not bool(player.get("has_pulse_rifle")) and (chapter_id == 2 or chapter_id == 3 or chapter_id == 4):
		wanted_equipment = "pulse_rifle"
	elif has_emergency_fuse and not bool(player.get("has_acid_suit")) and (chapter_id == 2 or chapter_id == 4):
		wanted_equipment = "acid_suit"
	if wanted_equipment.is_empty():
		return {}
	for point in interaction_points:
		if String(point.get("type", "")) == "special_equipment" and String(point.get("supply_type", "")) == wanted_equipment and not bool(point.get("used", false)):
			return {"position": point["position"], "label": String(point.get("prompt", "特殊裝備"))}
	return {}
func _autopilot_run_navigation(target_info: Dictionary, delta: float) -> void:
	# Stop following a previous combat target once the survivor resumes objectives.
	autopilot_camera_aim_active = false
	var target_position: Vector3 = target_info.get("position", player.global_position)
	var objective_label := String(target_info.get("label", "目標"))
	if objective_label != autopilot_trace_last_objective:
		autopilot_trace_last_objective = objective_label
		_autopilot_log("OBJECTIVE", "%s at (%.2f,%.2f,%.2f)" % [objective_label, target_position.x, target_position.y, target_position.z])
	var nearest_index := _nearest_interaction_index(3.1)
	if nearest_index >= 0:
		var point: Dictionary = interaction_points[nearest_index]
		var point_position: Vector3 = point["position"]
		var point_distance := Vector2(point_position.x - player.global_position.x, point_position.z - player.global_position.z).length()
		if point_distance <= 2.8:
			_autopilot_stop_movement()
			_autopilot_update_status("自動演示：%s" % String(point.get("prompt", "互動")))
			if autopilot_action_timer <= 0.0:
				request_interact()
				autopilot_action_timer = 0.8
			return
	_autopilot_update_status("自動演示：前往%s" % String(target_info.get("label", "任務目標")))
	_autopilot_move_toward(target_position, 1.0, delta)

func _autopilot_run_combat(delta: float) -> void:
	if not _autopilot_enemy_is_targetable(autopilot_combat_target):
		_autopilot_set_combat_target(_autopilot_nearest_enemy())
	else:
		var better_target := _autopilot_nearest_enemy()
		if is_instance_valid(better_target) and better_target != autopilot_combat_target:
			_autopilot_set_combat_target(better_target)
	var target := autopilot_combat_target
	if not is_instance_valid(target):
		_autopilot_stop_movement()
		return


	var offset := player.global_position - target.global_position
	offset.y = 0.0
	var distance := offset.length()
	var is_boss := bool(target.get("is_boss"))
	if is_boss and distance < 8.5 and _autopilot_try_boss_dodge(target, delta):
		return

	# Do not make the survivor walk all the way to an arbitrary 4 m firing
	# position. If there is a real line of sight, stop and shoot immediately.
	# This lets the player fight from the corridor or a doorway instead of
	# endlessly weaving between crowded props in a room.
	if distance <= 32.0 and _autopilot_has_clear_shot(target):
		_autopilot_attack_enemy(target, delta)
		return

	var target_position := target.global_position
	var route_waypoint := _get_autopilot_route_waypoint(player.global_position, target_position)
	var route_leg_distance := Vector2(route_waypoint.x - player.global_position.x, route_waypoint.z - player.global_position.z).length()
	var is_final_leg := Vector2(route_waypoint.x - target_position.x, route_waypoint.z - target_position.z).length() < 0.35
	if not is_final_leg and route_leg_distance > 1.1:
		autopilot_camera_aim_active = false
		_autopilot_update_status("自動演示：沿走廊尋找射擊位置")
		_autopilot_move_toward(route_waypoint, 0.85, delta)
		return

	var desired_range := 7.0 if is_boss else 8.0
	if distance > desired_range:
		var away := offset.normalized() if distance > 0.01 else Vector3.BACK
		var approach_position := target.global_position + away * desired_range
		autopilot_camera_aim_active = false
		_autopilot_update_status("自動演示：接近並尋找%s的射擊角度" % String(target.name))
		_autopilot_move_toward(approach_position, 0.8, delta)
		return

	# At close range, keep facing the target and retry line-of-sight acquisition;
	# do not strafe around it in a tight circle.
	_autopilot_stop_movement()
	_autopilot_set_aim(target, delta)
	_autopilot_update_status("自動演示：調整瞄準%s" % String(target.name))

func _autopilot_has_clear_shot(enemy: Node3D) -> bool:
	if not is_instance_valid(player) or not is_instance_valid(enemy) or not is_instance_valid(camera):
		return false
	var distance := player.global_position.distance_to(enemy.global_position)
	if distance > 34.0:
		return false
	var origin := camera.global_position
	var exclusions: Array[RID] = [player.get_rid()]
	var space := get_world_3d().direct_space_state
	for height in [0.95, 1.42]:
		var target_point: Vector3 = enemy.global_position + Vector3.UP * height
		var query := PhysicsRayQueryParameters3D.create(origin, target_point, player.collision_mask, exclusions)
		query.collide_with_areas = false
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit.get("collider") == enemy:
			return true
	return false

func _autopilot_set_combat_target(target: Node3D) -> void:
	if autopilot_combat_target == target:
		return
	autopilot_combat_target = target
	autopilot_combat_target_lost_sight_timer = 0.0
	autopilot_combat_target_lock_timer = 0.0


func _autopilot_attack_enemy(target: Node3D, delta: float) -> void:
	if not is_instance_valid(player) or not _autopilot_enemy_is_targetable(target):
		return
	# Keep one live target across decision ticks. _autopilot_nearest_enemy()
	# applies a small challenger threshold so nearby enemies do not make the
	# survivor flick its aim and movement direction every few frames.
	_autopilot_set_combat_target(target)
	var target_instance_id := target.get_instance_id()
	if target_instance_id != autopilot_trace_last_target_id:
		autopilot_trace_last_target_id = target_instance_id
		_autopilot_log("TARGET_LOCK", "%s hp=%d distance=%.2fm" % [String(target.name), int(target.get("health")), player.global_position.distance_to(target.global_position)])
	_autopilot_set_aim(target, delta)
	var distance := player.global_position.distance_to(target.global_position)
	if distance <= 13.0:
		_autopilot_combat_strafe(target, delta)
	else:
		_autopilot_stop_movement()
	_autopilot_update_status("自動戰鬥：攻擊%s" % String(target.name))

	var is_boss := bool(target.get("is_boss"))
	var active_weapon := String(player.get("current_weapon"))
	# Use the chapter's electromagnetic rifle against the Omega boss, and
	# switch to a precision weapon for distant ordinary targets when available.
	if is_boss and (chapter_id == 2 or chapter_id == 4) and bool(player.get("has_pulse_rifle")) and active_weapon != "pulse_rifle":
		request_weapon_switch("pulse_rifle")
		return
	if not is_boss and distance > 14.0 and bool(player.get("has_pulse_rifle")) and active_weapon != "pulse_rifle" and int(player.get("pulse_rifle_ammo")) + int(player.get("pulse_rifle_reserve_ammo")) > 0:
		request_weapon_switch("pulse_rifle")
		return
	if not is_boss and distance > 14.0 and active_weapon == "shotgun" and int(player.get("pistol_ammo")) + int(player.get("pistol_reserve_ammo")) > 0:
		request_weapon_switch("pistol")
		return
	if not is_boss and distance <= 8.0 and active_weapon in ["pistol", "pulse_rifle"] and int(player.get("ammo")) + int(player.get("reserve_ammo")) > 0:
		request_weapon_switch("shotgun")
		return

	active_weapon = String(player.get("current_weapon"))
	if int(player.call("get_active_ammo")) <= 0:
		if int(player.call("get_active_reserve_ammo")) > 0:
			if not bool(player.get("is_reloading")):
				request_player_reload()
			return
		if active_weapon != "pistol" and int(player.get("pistol_ammo")) + int(player.get("pistol_reserve_ammo")) > 0:
			request_weapon_switch("pistol")
			return
		if active_weapon != "knife":
			request_weapon_switch("knife")
			return

	if String(target.get("boss_archetype")) == "omega":
		_autopilot_update_status("自動戰鬥：瞄準 Ω 胸前核心")
	var ray_target := _autopilot_get_center_ray_aim_assist_target()
	if ray_target != target:
		autopilot_fire_gate_log_timer += delta
		if autopilot_fire_gate_log_timer >= 0.8:
			autopilot_fire_gate_log_timer = 0.0
			var ray_target_name := String(ray_target.name) if is_instance_valid(ray_target) else "none"
			var aim_dot := -1.0
			var aim_miss := -1.0
			if is_instance_valid(camera) and autopilot_camera_aim_active:
				var desired_direction := (autopilot_camera_aim_point - camera.global_position).normalized()
				aim_dot = (-camera.global_basis.z.normalized()).dot(desired_direction)
				var active_camera := get_viewport().get_camera_3d()
				if is_instance_valid(active_camera):
					var ray_center := get_viewport().get_visible_rect().size * 0.5
					var ray_origin := active_camera.project_ray_origin(ray_center)
					var ray_direction := active_camera.project_ray_normal(ray_center).normalized()
					var target_point := autopilot_camera_aim_point
					var along_ray := (target_point - ray_origin).dot(ray_direction)
					var closest_point := ray_origin + ray_direction * along_ray
					aim_miss = closest_point.distance_to(target_point)
			_autopilot_log("AIM_GATE_WAIT", "wanted=%s ray_target=%s aim_dot=%.4f aim_miss=%.2fm distance=%.2fm" % [
				String(target.name), ray_target_name, aim_dot, aim_miss, distance
			])
		_autopilot_update_status("自動戰鬥：準星校準目標")
		return
	# Fire only when the weapon's own line-of-sight aim assist confirms this exact
	# target. This is the same helper _fire_weapon uses to apply the shot damage.
	autopilot_fire_gate_log_timer = 0.0
	if not bool(player.get("is_reloading")) and not bool(player.get("is_switching_weapon")) and float(player.get("fire_cooldown")) <= 0.0:
		request_player_fire("autopilot_combat", true)


func _autopilot_combat_strafe(target: Node3D, delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(target):
		keyboard_move_vector = Vector2.ZERO
		sprint_pressed = false
		return
	var offset := player.global_position - target.global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance > 13.0 or distance < 0.01:
		_autopilot_stop_movement()
		return

	# Shotgun-range engagements should be deliberate: hold position and let the
	# camera settle instead of circling at 3.6-8 m. Only retreat when crowded;
	# wider engagements use measured lateral movement for survivability.
	var enemy_winding_up := float(target.get("attack_windup")) > 0.0 or float(target.get("boss_charge_timer")) > 0.0
	if distance >= 3.6 and distance <= 8.0 and not enemy_winding_up:
		_autopilot_stop_movement()
		autopilot_combat_strafe_timer = maxf(0.0, autopilot_combat_strafe_timer - delta)
		return

	autopilot_combat_strafe_timer = maxf(0.0, autopilot_combat_strafe_timer - delta)
	if autopilot_combat_strafe_timer <= 0.0:
		autopilot_combat_strafe_sign *= -1.0
		# Hold a flank for a little longer instead of twitching left/right.
		autopilot_combat_strafe_timer = randf_range(3.4, 4.4)
	var movement_direction := offset.normalized() if distance < 3.6 else Vector3(-offset.z, 0.0, offset.x).normalized() * autopilot_combat_strafe_sign
	var candidate_position := player.global_position + movement_direction * 0.90
	if _autopilot_segment_is_blocked(player.global_position, candidate_position):
		movement_direction = offset.normalized() if distance < 3.6 else -movement_direction
		candidate_position = player.global_position + movement_direction * 0.90
		if _autopilot_segment_is_blocked(player.global_position, candidate_position):
			keyboard_move_vector = Vector2.ZERO
			sprint_pressed = false
			autopilot_combat_strafe_timer = 0.18
			return
		autopilot_combat_strafe_sign *= -1.0

	var local_direction := movement_direction.rotated(Vector3.UP, camera_yaw)
	keyboard_move_vector = Vector2(local_direction.x, local_direction.z).normalized()
	sprint_pressed = false
	if not autopilot_trace_last_move_active or autopilot_trace_last_move_target.distance_to(candidate_position) > 0.8:
		_autopilot_log("COMBAT_STRAFE", "target=%s strafe_to=(%.2f,%.2f) distance=%.2f" % [String(target.name), candidate_position.x, candidate_position.z, distance])
		autopilot_trace_last_move_target = candidate_position
	autopilot_trace_last_move_active = true


func _autopilot_enemy_is_targetable(enemy: Node3D) -> bool:
	if not is_instance_valid(enemy) or bool(enemy.get("is_dying")) or int(enemy.get("health")) <= 0:
		return false
	# The chapter boss deliberately ignores hits before its room objective is complete.
	if bool(enemy.get("is_boss")) and not bool(enemy.get("boss_unlocked")):
		return false
	return true


func _autopilot_nearest_enemy_distance() -> float:
	if not is_instance_valid(player):
		return INF
	var best_distance := INF
	for candidate in get_tree().get_nodes_in_group("infected"):
		var enemy := candidate as Node3D
		if not _autopilot_enemy_is_targetable(enemy):
			continue
		best_distance = minf(best_distance, player.global_position.distance_to(enemy.global_position))
	return best_distance


func _autopilot_nearest_enemy() -> Node3D:
	var best_enemy: Node3D
	var best_score := INF
	for candidate in get_tree().get_nodes_in_group("infected"):
		var enemy := candidate as Node3D
		if not _autopilot_enemy_is_targetable(enemy):
			continue
		var distance := Vector2(enemy.global_position.x - player.global_position.x, enemy.global_position.z - player.global_position.z).length()
		var score := distance
		if distance <= 34.0 and _autopilot_has_clear_shot(enemy):
			score -= 5.0
		if float(enemy.get("attack_windup")) > 0.0 or float(enemy.get("boss_charge_timer")) > 0.0:
			score -= 2.5
		if bool(enemy.get("is_boss")):
			score -= 1.0
		if score < best_score:
			best_score = score
			best_enemy = enemy

	# Hysteresis keeps a live, damageable target; locked bosses are never retained.
	var locked := autopilot_combat_target as Node3D
	if _autopilot_enemy_is_targetable(locked):
		var locked_distance := player.global_position.distance_to(locked.global_position)
		if locked_distance <= 20.0:
			var locked_has_clear_shot := _autopilot_has_clear_shot(locked)
			if not locked_has_clear_shot and _autopilot_target_lock_grace_active():
				return locked
			if locked_has_clear_shot:
				if not is_instance_valid(best_enemy) or best_enemy == locked:
					return locked
				var challenger_distance := player.global_position.distance_to(best_enemy.global_position)
				var locked_winding_up := float(locked.get("attack_windup")) > 0.0 or float(locked.get("boss_charge_timer")) > 0.0
				var challenger_winding_up := float(best_enemy.get("attack_windup")) > 0.0 or float(best_enemy.get("boss_charge_timer")) > 0.0
				var boss_priority := bool(best_enemy.get("is_boss")) and not bool(locked.get("is_boss"))
				var challenger_is_materially_closer := challenger_distance + 3.5 < locked_distance
				var urgent_close_attack := challenger_winding_up and not locked_winding_up and challenger_distance <= 5.5
				# Keep a visible target long enough to aim and fire; only a very close
				# winding-up attacker may interrupt this short lock window.
				if _autopilot_target_min_lock_active() and not urgent_close_attack:
					return locked
				if not boss_priority and not (challenger_winding_up and not locked_winding_up) and not challenger_is_materially_closer:
					return locked
	return best_enemy

func _get_autopilot_route_waypoint(current_position: Vector3, destination: Vector3) -> Vector3:
	var destination_side := 0
	if absf(destination.x) > 3.8:
		destination_side = -1 if destination.x < 0.0 else 1
	# The research-lab wings are split by a solid divider at z=1.35. There
	# are only two real crossings: the north doors at z=7.5 and south doors
	# at z=-8.0. A target anywhere in the south half of a wing (including
	# z=0) must never create the old, impossible waypoint at z=0.
	var destination_gate_z := 7.5 if destination.z >= AUTOPILOT_WING_DIVIDER_Z else -8.0
	var current_side := 0
	if absf(current_position.x) > 3.8:
		current_side = -1 if current_position.x < 0.0 else 1
	var current_gate_z := 7.5 if current_position.z >= AUTOPILOT_WING_DIVIDER_Z else -8.0

	# If the destination is in the central corridor, a survivor already in a
	# side wing must first leave through that wing's nearest real doorway.
	if destination_side == 0:
		return Vector3(0.0, 0.0, current_gate_z) if current_side != 0 else destination

	if current_side != 0:
		if current_side == destination_side and is_equal_approx(current_gate_z, destination_gate_z):
			return destination
		return Vector3(0.0, 0.0, current_gate_z)
	if absf(current_position.z - destination_gate_z) > 1.25:
		return Vector3(0.0, 0.0, destination_gate_z)
	return Vector3(float(destination_side) * 5.4, 0.0, destination_gate_z)

func _autopilot_move_toward(target_position: Vector3, stop_distance: float, delta: float) -> bool:
	var direction := target_position - player.global_position
	direction.y = 0.0
	var distance := direction.length()
	if distance <= stop_distance:
		_autopilot_stop_movement()
		return true

	_autopilot_watch_for_stuck(delta, target_position)
	var steering_target := target_position
	var wall_recovery_active := false
	if autopilot_wall_recovery_active:
		var wall_distance := Vector2(
			player.global_position.x - autopilot_wall_contact_position.x,
			player.global_position.z - autopilot_wall_contact_position.z
		).length()
		if wall_distance > 1.25:
			autopilot_wall_recovery_active = false
			_autopilot_log("WALL_RECOVERED", "moved %.2fm away from the collision point" % wall_distance)
		else:
			wall_recovery_active = true
	var direct_blocked := wall_recovery_active or _autopilot_segment_is_blocked(player.global_position, target_position)
	if direct_blocked != autopilot_trace_last_direct_blocked:
		autopilot_trace_last_direct_blocked = direct_blocked
		_autopilot_log("PATH_BLOCKED" if direct_blocked else "PATH_CLEAR", "goal=(%.2f,%.2f) path_points=%d" % [target_position.x, target_position.z, autopilot_path.size()])
	autopilot_path_retry_timer = maxf(0.0, autopilot_path_retry_timer - delta)
	var goal_delta := Vector2(target_position.x - autopilot_path_goal.x, target_position.z - autopilot_path_goal.z).length()
	var goal_changed := autopilot_path_goal == Vector3.ZERO or goal_delta > 1.6

	if autopilot_force_repath or direct_blocked:
		# A failed browser path must not be rebuilt on every 10 Hz decision tick.
		# Retry with a short backoff while the escape-step logic searches for a way out.
		var retry_due := autopilot_path.is_empty() and autopilot_path_retry_timer <= 0.0
		if goal_changed or retry_due or autopilot_force_repath:
			var path_started_usec := Time.get_ticks_usec()
			autopilot_path = _autopilot_build_path(player.global_position, target_position)
			var path_elapsed_ms := float(Time.get_ticks_usec() - path_started_usec) / 1000.0
			autopilot_path_goal = target_position
			autopilot_path_index = 0
			autopilot_force_repath = false
			autopilot_path_retry_timer = 0.85 if autopilot_path.is_empty() else 0.0
			_autopilot_log("PATH_BUILD", "ms=%.1f points=%d goal=(%.2f,%.2f)" % [path_elapsed_ms, autopilot_path.size(), target_position.x, target_position.z])
			if not autopilot_path.is_empty():
				_autopilot_update_status("自動演示：偵測障礙，正在繞行")
	elif not direct_blocked:
		autopilot_path.clear()
		autopilot_path_index = 0
		autopilot_path_goal = Vector3.ZERO
		autopilot_path_retry_timer = 0.0
		autopilot_escape_target = Vector3.ZERO
		autopilot_escape_timer = 0.0

	if not autopilot_path.is_empty():
		while autopilot_path_index < autopilot_path.size():
			var waypoint := autopilot_path[autopilot_path_index]
			var waypoint_distance := Vector2(waypoint.x - player.global_position.x, waypoint.z - player.global_position.z).length()
			if waypoint_distance > 0.62:
				break
			autopilot_path_index += 1
		if autopilot_path_index < autopilot_path.size():
			steering_target = autopilot_path[autopilot_path_index]
		else:
			autopilot_path.clear()
			autopilot_path_index = 0

	if direct_blocked and autopilot_path.is_empty():
		# Never keep pushing into a wall when the map is too cluttered or no
		# connected route exists. Make a short, collision-checked escape step.
		if autopilot_escape_timer <= 0.0:
			autopilot_escape_target = _autopilot_find_escape_step(target_position)
			autopilot_escape_timer = 1.6
			if autopilot_escape_target == Vector3.ZERO:
				_autopilot_log("NO_ESCAPE", "blocked at current position; requested goal=(%.2f,%.2f)" % [target_position.x, target_position.z])
			else:
				_autopilot_log("ESCAPE_STEP", "escape_to=(%.2f,%.2f)" % [autopilot_escape_target.x, autopilot_escape_target.z])
		if autopilot_escape_target == Vector3.ZERO:
			autopilot_escape_timer = maxf(0.0, autopilot_escape_timer - delta)
			_autopilot_stop_movement()
			_autopilot_update_status("自動演示：通道受阻，停止硬撞並重新找路")
			return false
		steering_target = autopilot_escape_target
		autopilot_escape_timer = maxf(0.0, autopilot_escape_timer - delta)
		if player.global_position.distance_to(autopilot_escape_target) <= 0.45:
			autopilot_escape_target = Vector3.ZERO
			autopilot_path.clear()

	var steering_direction := steering_target - player.global_position
	steering_direction.y = 0.0
	if steering_direction.length_squared() < 0.0001:
		_autopilot_stop_movement()
		return false
	var world_direction := steering_direction.normalized()
	autopilot_last_steering_direction = world_direction
	var desired_yaw := atan2(world_direction.x, -world_direction.z)
	# Ease navigation turns so frequent path corrections do not whip the camera.
	_autopilot_turn_camera_toward(desired_yaw, AUTOPILOT_NAV_CAMERA_TURN_RATE * delta)
	var local_direction := world_direction.rotated(Vector3.UP, camera_yaw)
	keyboard_move_vector = Vector2(local_direction.x, local_direction.z).normalized()
	var threat_distance := _autopilot_nearest_enemy_distance()
	# Sprint only through a clear, safe stretch; keep standard speed near
	# infected, doorways and obstacle-heavy routes.
	sprint_pressed = distance > 6.5 and not direct_blocked and threat_distance > 10.0
	var movement_started := not autopilot_trace_last_move_active
	var steering_changed := autopilot_trace_last_move_target.distance_to(steering_target) > 0.85
	if movement_started or steering_changed:
		_autopilot_log("MOVE_START" if movement_started else "MOVE_RETARGET", "steer=(%.2f,%.2f) goal=(%.2f,%.2f) distance=%.2f blocked=%s sprint=%s" % [
			steering_target.x, steering_target.z, target_position.x, target_position.z, distance, str(direct_blocked), str(sprint_pressed)
		])
	autopilot_trace_last_move_active = true
	autopilot_trace_last_move_target = steering_target
	autopilot_camera_aim_active = false
	return false

func _autopilot_watch_for_stuck(delta: float, target_position: Vector3) -> void:
	autopilot_stuck_sample_timer += delta
	if not autopilot_has_sampled_position:
		autopilot_last_sample_position = player.global_position
		autopilot_last_goal_distance = Vector2(target_position.x - player.global_position.x, target_position.z - player.global_position.z).length()
		autopilot_has_sampled_position = true
		return
	if autopilot_stuck_sample_timer < 0.70:
		return
	var moved := Vector2(
		player.global_position.x - autopilot_last_sample_position.x,
		player.global_position.z - autopilot_last_sample_position.z
	).length()
	var current_goal_distance := Vector2(target_position.x - player.global_position.x, target_position.z - player.global_position.z).length()
	var progress := autopilot_last_goal_distance - current_goal_distance
	_autopilot_log("PROGRESS_SAMPLE", "moved=%.3fm goal_progress=%.3fm stuck=%.1fs goal_distance=%.2f" % [moved, progress, autopilot_stuck_duration, current_goal_distance])
	if keyboard_move_vector.length() > 0.15 and (moved < 0.10 or progress < 0.12):
		autopilot_stuck_duration += autopilot_stuck_sample_timer
	else:
		autopilot_stuck_duration = 0.0
		autopilot_escape_target = Vector3.ZERO
		autopilot_escape_timer = 0.0
	autopilot_last_sample_position = player.global_position
	autopilot_last_goal_distance = current_goal_distance
	autopilot_stuck_sample_timer = 0.0
	if autopilot_stuck_duration >= 1.8:
		autopilot_stuck_duration = 0.0
		autopilot_force_repath = true
		autopilot_path.clear()
		autopilot_path_index = 0
		autopilot_escape_target = Vector3.ZERO
		_autopilot_log("STUCK_REPATH", "no_progress=1.8s goal=(%.2f,%.2f); rebuild path" % [target_position.x, target_position.z])
		_autopilot_update_status("自動演示：前進無效，切換繞行方向")

func _autopilot_query_exclusions() -> Array[RID]:
	var exclusions: Array[RID] = []
	if is_instance_valid(player):
		exclusions.append(player.get_rid())
	for enemy_node in get_tree().get_nodes_in_group("infected"):
		if enemy_node is CollisionObject3D and is_instance_valid(enemy_node):
			exclusions.append((enemy_node as CollisionObject3D).get_rid())
	return exclusions

func _autopilot_segment_is_blocked(from_position: Vector3, to_position: Vector3) -> bool:
	if not is_instance_valid(player):
		return false
	var flat := to_position - from_position
	flat.y = 0.0
	if flat.length() < 0.65:
		return false
	if _autopilot_known_obstacle_segment_blocked(from_position, to_position):
		return true
	var side := Vector3(-flat.z, 0.0, flat.x).normalized() * 0.24
	var exclusions := _autopilot_query_exclusions()
	var space := get_world_3d().direct_space_state
	if _is_browser_runtime():
		# Three waist-height rays bound browser collision checks.
		for offset in [Vector3.ZERO, side, -side]:
			var ray_start: Vector3 = from_position + Vector3.UP * 0.94 + offset
			var ray_end: Vector3 = to_position + Vector3.UP * 0.94 + offset
			var ray := PhysicsRayQueryParameters3D.create(ray_start, ray_end, player.collision_mask, exclusions)
			ray.collide_with_areas = false
			if not space.intersect_ray(ray).is_empty():
				return true
		return false
	for offset in [Vector3.ZERO, side, -side]:
		for height in [0.42, 0.94, 1.46]:
			var ray_start: Vector3 = from_position + Vector3.UP * height + offset
			var ray_end: Vector3 = to_position + Vector3.UP * height + offset
			var ray := PhysicsRayQueryParameters3D.create(ray_start, ray_end, player.collision_mask, exclusions)
			ray.collide_with_areas = false
			if not space.intersect_ray(ray).is_empty():
				return true
	return false


func _ensure_autopilot_navigation_shape() -> void:
	if not is_instance_valid(autopilot_navigation_shape):
		autopilot_navigation_shape = CapsuleShape3D.new()
		autopilot_navigation_shape.radius = 0.31
		autopilot_navigation_shape.height = 1.72

func _autopilot_known_obstacle_cell(world_x: float, world_z: float) -> bool:
	# Imported hospital gurneys are visual GLB assets; their collision metadata is
	# not guaranteed to be present in every export. Keep each TRIAGE bed as its
	# own footprint with a small safety margin. The previous combined rectangle
	# extended into the south aisle and marked the real doorway approach as blocked.
	if chapter_id == 1:
		for bed_center_x in [-10.4, -6.7]:
			if absf(world_x - float(bed_center_x)) <= 1.90 and absf(world_z - 10.0) <= 1.12:
				return true
		# The quarantine beds sit on either side of a deliberately open center lane.
		# Keep the two bed footprints blocked without sealing the whole corridor.
		if world_z >= -17.65 and world_z <= -14.05:
			var left_bed_zone := world_x >= -2.95 and world_x <= -0.70
			var right_bed_zone := world_x >= 0.70 and world_x <= 2.95
			return left_bed_zone or right_bed_zone
	return false


func _autopilot_known_obstacle_segment_blocked(from_position: Vector3, to_position: Vector3) -> bool:
	var flat := to_position - from_position
	flat.y = 0.0
	var sample_count := maxi(1, ceili(flat.length() / 0.28))
	for sample_index in range(sample_count + 1):
		var sample := from_position.lerp(to_position, float(sample_index) / float(sample_count))
		if _autopilot_known_obstacle_cell(sample.x, sample.z):
			return true
	return false


func _autopilot_nav_cell_blocked(world_x: float, world_z: float, query: PhysicsShapeQueryParameters3D, space: PhysicsDirectSpaceState3D) -> bool:
	if _autopilot_known_obstacle_cell(world_x, world_z):
		return true
	_ensure_autopilot_navigation_shape()
	query.shape = autopilot_navigation_shape
	query.transform = Transform3D(Basis(), Vector3(world_x, player.global_position.y + 0.96, world_z))
	return not space.intersect_shape(query, 1).is_empty()

func _autopilot_find_nearest_open_cell(blocked: PackedByteArray, columns: int, rows: int, minimum_x: float, minimum_z: float, cell_size: float, requested: Vector3) -> int:
	var best_id := -1
	var best_distance := INF
	for row in range(rows):
		for column in range(columns):
			var index := row * columns + column
			if blocked[index] != 0:
				continue
			var world_x := minimum_x + float(column) * cell_size
			var world_z := minimum_z + float(row) * cell_size
			var distance := Vector2(world_x - requested.x, world_z - requested.z).length_squared()
			if distance < best_distance:
				best_distance = distance
				best_id = index + 1
	return best_id

func _autopilot_build_path(from_position: Vector3, to_position: Vector3) -> Array[Vector3]:
	if _is_browser_runtime():
		return _autopilot_build_browser_path(from_position, to_position)
	var result: Array[Vector3] = []
	if not is_instance_valid(player):
		return result
	_ensure_autopilot_navigation_shape()
	var cell_size := 0.65
	var margin := 5.25
	var minimum_x := floorf((minf(from_position.x, to_position.x) - margin) / cell_size) * cell_size
	var maximum_x := ceilf((maxf(from_position.x, to_position.x) + margin) / cell_size) * cell_size
	var minimum_z := floorf((minf(from_position.z, to_position.z) - margin) / cell_size) * cell_size
	var maximum_z := ceilf((maxf(from_position.z, to_position.z) + margin) / cell_size) * cell_size
	var columns := ceili((maximum_x - minimum_x) / cell_size) + 1
	var rows := ceili((maximum_z - minimum_z) / cell_size) + 1
	while columns * rows > 2200:
		cell_size += 0.05
		minimum_x = floorf((minf(from_position.x, to_position.x) - margin) / cell_size) * cell_size
		maximum_x = ceilf((maxf(from_position.x, to_position.x) + margin) / cell_size) * cell_size
		minimum_z = floorf((minf(from_position.z, to_position.z) - margin) / cell_size) * cell_size
		maximum_z = ceilf((maxf(from_position.z, to_position.z) + margin) / cell_size) * cell_size
		columns = ceili((maximum_x - minimum_x) / cell_size) + 1
		rows = ceili((maximum_z - minimum_z) / cell_size) + 1

	var blocked := PackedByteArray()
	blocked.resize(columns * rows)
	var astar := AStar2D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = autopilot_navigation_shape
	query.collision_mask = player.collision_mask
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.margin = 0.015
	query.exclude = _autopilot_query_exclusions()
	var space := get_world_3d().direct_space_state

	for row in range(rows):
		for column in range(columns):
			var index := row * columns + column
			var world_x := minimum_x + float(column) * cell_size
			var world_z := minimum_z + float(row) * cell_size
			var is_blocked := _autopilot_nav_cell_blocked(world_x, world_z, query, space)
			blocked[index] = 1 if is_blocked else 0
			if not is_blocked:
				astar.add_point(index + 1, Vector2(world_x, world_z))

	# Build an eight-way graph, but never allow diagonal corner-cutting through walls.
	for row in range(rows):
		for column in range(columns):
			var index := row * columns + column
			if blocked[index] != 0:
				continue
			var point_id := index + 1
			for offset in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var next_x: int = column + offset.x
				var next_z: int = row + offset.y
				if next_x < 0 or next_x >= columns or next_z < 0 or next_z >= rows:
					continue
				var next_index: int = next_z * columns + next_x
				if blocked[next_index] != 0:
					continue
				if offset.x != 0 and offset.y != 0:
					var horizontal_index: int = row * columns + next_x
					var vertical_index: int = next_z * columns + column
					if blocked[horizontal_index] != 0 or blocked[vertical_index] != 0:
						continue
				astar.connect_points(point_id, next_index + 1, true)

	var start_id := _autopilot_find_nearest_open_cell(blocked, columns, rows, minimum_x, minimum_z, cell_size, from_position)
	var goal_id := _autopilot_find_nearest_open_cell(blocked, columns, rows, minimum_x, minimum_z, cell_size, to_position)
	if start_id < 0 or goal_id < 0 or start_id == goal_id:
		return result
	var raw_path := astar.get_id_path(start_id, goal_id)
	if raw_path.size() < 2:
		return result

	# Smooth the grid route by joining the furthest visible cells without crossing walls.
	var raw_points: Array[Vector3] = []
	for point_id in raw_path:
		var point: Vector2 = astar.get_point_position(int(point_id))
		raw_points.append(Vector3(point.x, player.global_position.y, point.y))
	var anchor := from_position
	var raw_index := 1
	while raw_index < raw_points.size():
		var best_index := raw_index
		for candidate_index in range(raw_points.size() - 1, raw_index - 1, -1):
			if not _autopilot_segment_is_blocked(anchor, raw_points[candidate_index]):
				best_index = candidate_index
				break
		result.append(raw_points[best_index])
		anchor = raw_points[best_index]
		raw_index = best_index + 1
	return result


func _autopilot_build_browser_path(from_position: Vector3, to_position: Vector3) -> Array[Vector3]:
	# Web builds never run the native multi-thousand-cell physics A* scan.
	# Probe a small set of short steering steps and replan at the next AI tick.
	var result: Array[Vector3] = []
	if not is_instance_valid(player):
		return result
	var desired := to_position - from_position
	desired.y = 0.0
	if desired.length_squared() < 0.01:
		return result
	var desired_direction := desired.normalized()
	var best_score := -INF
	var best_position := Vector3.ZERO
	for angle in [0.0, 0.52, -0.52, 1.05, -1.05, 1.57, -1.57, PI]:
		var candidate_direction := desired_direction.rotated(Vector3.UP, float(angle))
		var candidate := from_position + candidate_direction * 2.0
		if _autopilot_segment_is_blocked(from_position, candidate):
			continue
		var remaining := Vector2(to_position.x - candidate.x, to_position.z - candidate.z).length()
		var score := _autopilot_browser_direction_score(candidate_direction, desired_direction) - remaining * 0.04
		if score > best_score:
			best_score = score
			best_position = candidate
	if best_position != Vector3.ZERO:
		best_position.y = player.global_position.y
		result.append(best_position)
	return result


func _autopilot_browser_direction_score(candidate_direction: Vector3, desired_direction: Vector3) -> float:
	var alignment_score := candidate_direction.dot(desired_direction) * 4.0
	var continuity_score := 0.0
	if autopilot_last_steering_direction.length_squared() > 0.01:
		continuity_score = candidate_direction.dot(autopilot_last_steering_direction.normalized()) * AUTOPILOT_NAV_CONTINUITY_WEIGHT
	return alignment_score + continuity_score


func _autopilot_find_escape_step(target_position: Vector3) -> Vector3:
	if not is_instance_valid(player):
		return Vector3.ZERO
	var desired := target_position - player.global_position
	desired.y = 0.0
	if desired.length_squared() < 0.001:
		return Vector3.ZERO
	if _is_browser_runtime():
		var desired_direction := desired.normalized()
		var best_score := -INF
		var best_position := Vector3.ZERO
		for angle in [0.0, 0.65, -0.65, 1.3, -1.3, PI]:
			var candidate_direction := desired_direction.rotated(Vector3.UP, float(angle))
			var candidate := player.global_position + candidate_direction * 1.35
			if _autopilot_segment_is_blocked(player.global_position, candidate):
				continue
			var score := _autopilot_browser_direction_score(candidate_direction, desired_direction)
			if score > best_score:
				best_score = score
				best_position = candidate
		return best_position
	_ensure_autopilot_navigation_shape()
	var navigation_query := PhysicsShapeQueryParameters3D.new()
	navigation_query.shape = autopilot_navigation_shape
	navigation_query.collision_mask = player.collision_mask
	navigation_query.collide_with_areas = false
	navigation_query.collide_with_bodies = true
	navigation_query.margin = 0.015
	navigation_query.exclude = _autopilot_query_exclusions()
	var space := get_world_3d().direct_space_state
	var best_score := -INF
	var best_position := Vector3.ZERO
	for angle in [0.0, PI / 4.0, -PI / 4.0, PI / 2.0, -PI / 2.0, PI]:
		var candidate_direction := desired.normalized().rotated(Vector3.UP, angle)
		var candidate := player.global_position + candidate_direction * 1.35
		if _autopilot_nav_cell_blocked(candidate.x, candidate.z, navigation_query, space):
			continue
		var score := candidate_direction.dot(desired.normalized())
		if score > best_score:
			best_score = score
			best_position = candidate
	return best_position


func _autopilot_turn_camera_toward(desired_yaw: float, max_radians: float) -> void:
	var current_yaw := wrapf(camera_yaw, -PI, PI)
	var normalized_target := wrapf(desired_yaw, -PI, PI)
	var shortest_delta := angle_difference(current_yaw, normalized_target)
	camera_yaw = wrapf(current_yaw + clampf(shortest_delta, -max_radians, max_radians), -PI, PI)


func _autopilot_target_lock_grace_active() -> bool:
	return autopilot_combat_target_lost_sight_timer < AUTOPILOT_TARGET_LOS_GRACE


func _autopilot_target_min_lock_active() -> bool:
	return autopilot_combat_target_lock_timer < AUTOPILOT_TARGET_MIN_LOCK

func _autopilot_set_aim(enemy: Node3D, delta: float = 0.016) -> void:
	var aim_point := enemy.global_position + Vector3.UP * 0.95
	if String(enemy.get("boss_archetype")) == "omega":
		aim_point = enemy.to_global(Vector3(0.0, 1.12, -0.42))
	elif is_instance_valid(camera) and is_instance_valid(player):
		# Prefer the head hit zone for a clean precision shot. If cover blocks
		# the head, deliberately fall back to the torso instead of firing blind.
		var head_point := enemy.global_position + Vector3.UP * 1.95
		var head_query := PhysicsRayQueryParameters3D.create(camera.global_position, head_point, player.collision_mask, [player.get_rid()])
		head_query.collide_with_areas = false
		var head_hit := get_world_3d().direct_space_state.intersect_ray(head_query)
		if not head_hit.is_empty() and head_hit.get("collider") == enemy:
			aim_point = head_point
	autopilot_camera_aim_point = aim_point
	autopilot_camera_aim_active = true
	var aim_origin := camera.global_position if is_instance_valid(camera) else player.global_position
	var direction := aim_point - aim_origin
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		var desired_yaw := atan2(direction.x, -direction.z)
		_autopilot_turn_camera_toward(desired_yaw, AUTOPILOT_COMBAT_CAMERA_TURN_RATE * maxf(delta, 0.001))


func _autopilot_get_center_ray_aim_assist_target() -> Node3D:
	if not is_instance_valid(player) or not player.has_method("_find_aim_assist_target"):
		return null
	var active_camera := get_viewport().get_camera_3d()
	if not is_instance_valid(active_camera):
		return null
	var screen_center := get_viewport().get_visible_rect().size * 0.5
	var ray_origin := active_camera.project_ray_origin(screen_center)
	var ray_direction := active_camera.project_ray_normal(screen_center).normalized()
	# Reuse the real weapon's assist logic, including its range, targetability,
	# and occlusion tests. AUTO therefore fires only when the shotgun/pistol/rifle
	# damage routine would actually accept this exact target.
	return player.call("_find_aim_assist_target", ray_origin, ray_direction) as Node3D


func _autopilot_camera_aim_aligned() -> bool:
	if not is_instance_valid(camera) or not autopilot_camera_aim_active:
		return false
	var desired_direction := (autopilot_camera_aim_point - camera.global_position).normalized()
	var camera_forward := -camera.global_basis.z.normalized()
	# Keep the reticle tightly centered on moving targets before firing.
	return camera_forward.dot(desired_direction) >= 0.9985

func _autopilot_camera_ray_tracks_target(target: Node3D) -> bool:
	# Use the exact center-screen ray used by player._fire_weapon(). The camera
	# basis can lag one rendered frame behind the latest aim request, so angle
	# alignment alone is not enough to authorize a shot.
	if not is_instance_valid(target) or not is_instance_valid(camera) or not autopilot_camera_aim_active:
		return false
	var active_camera := get_viewport().get_camera_3d()
	if not is_instance_valid(active_camera):
		return false
	var screen_center := get_viewport().get_visible_rect().size * 0.5
	var ray_origin := active_camera.project_ray_origin(screen_center)
	var ray_direction := active_camera.project_ray_normal(screen_center).normalized()
	var to_target := autopilot_camera_aim_point - ray_origin
	var along_ray := to_target.dot(ray_direction)
	if along_ray < 0.5 or along_ray > 34.0:
		return false
	var closest_point := ray_origin + ray_direction * along_ray
	return closest_point.distance_to(autopilot_camera_aim_point) <= 0.62


func _autopilot_try_boss_dodge(enemy: Node3D, delta: float) -> bool:
	if float(enemy.get("boss_charge_timer")) > 0.0:
		var charge_direction: Vector3 = enemy.get("boss_charge_direction")
		var lateral := Vector3(-charge_direction.z, 0.0, charge_direction.x).normalized()
		if lateral.length_squared() > 0.01:
			_autopilot_move_toward(player.global_position + lateral * 3.0, 0.35, delta)
			return true
	if float(enemy.get("boss_acid_pool_timer")) > 0.0:
		var acid_target: Vector3 = enemy.get("boss_acid_target")
		var away := player.global_position - acid_target
		away.y = 0.0
		if away.length() < 2.5:
			if away.length_squared() < 0.01:
				away = Vector3.RIGHT
			_autopilot_move_toward(player.global_position + away.normalized() * 3.5, 0.35, delta)
			return true
	return false

func notify_autopilot_wall_stall(position: Vector3, attempted_direction: Vector3) -> void:
	if not autopilot_enabled or game_paused or game_finished:
		return
	var now_msec := Time.get_ticks_msec()
	if now_msec - autopilot_last_wall_stall_notice_msec < 900:
		return
	autopilot_last_wall_stall_notice_msec = now_msec
	autopilot_wall_recovery_active = true
	autopilot_wall_contact_position = position
	autopilot_force_repath = true
	autopilot_path.clear()
	autopilot_path_index = 0
	autopilot_escape_target = Vector3.ZERO
	autopilot_escape_timer = 0.0
	_autopilot_log("WALL_STALL", "pos=(%.2f,%.2f,%.2f) attempted=(%.2f,%.2f,%.2f); clearing stale input and rebuilding route" % [position.x, position.y, position.z, attempted_direction.x, attempted_direction.y, attempted_direction.z])
	_autopilot_stop_movement()


func _autopilot_stop_movement() -> void:
	if autopilot_trace_last_move_active:
		_autopilot_log("MOVE_STOP", "movement input cleared")
	autopilot_trace_last_move_active = false
	autopilot_trace_last_move_target = Vector3.ZERO
	keyboard_move_vector = Vector2.ZERO
	sprint_pressed = false
	autopilot_stuck_duration = 0.0
	autopilot_stuck_sample_timer = 0.0
	autopilot_last_goal_distance = INF
	autopilot_progress_duration = 0.0
	autopilot_combat_strafe_timer = 0.0
	autopilot_has_sampled_position = false

func start_chapter_one_from_campaign() -> void:
	var scene_tree := get_tree()
	scene_tree.set_meta("quarantine_difficulty", difficulty_id)
	scene_tree.set_meta("quarantine_chapter", 1)
	scene_tree.set_meta("quarantine_autopilot", false)
	scene_tree.set_meta("quarantine_investigation_mode", false)
	game_paused = false
	scene_tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var change_error := scene_tree.change_scene_to_file("res://main.tscn")
	if change_error != OK:
		push_error("Unable to restart Chapter 1: %s" % error_string(change_error))
		_set_feedback("第一章載入失敗，請再試一次", 3.0)


func start_chapter_two() -> void:
	_start_unlocked_chapter(2)

func start_chapter_three() -> void:
	_start_unlocked_chapter(3)

func start_chapter_four() -> void:
	_start_unlocked_chapter(4)

func start_secret_chapter() -> void:
	_start_unlocked_chapter(5)

func start_next_chapter() -> void:
	_start_unlocked_chapter(chapter_id + 1)

func start_investigation_chapter(target_chapter: int) -> void:
	_start_unlocked_chapter(target_chapter, true)

func _start_unlocked_chapter(target_chapter: int, open_investigation_mode: bool = false) -> void:
	_refresh_campaign_unlocks()
	if target_chapter < 1 or target_chapter > 5:
		return
	var unlocked := target_chapter == 1 or (target_chapter == 2 and chapter2_unlocked) or (target_chapter == 3 and chapter3_unlocked) or (target_chapter == 4 and chapter4_unlocked) or (target_chapter == 5 and chapter5_unlocked and not open_investigation_mode)
	if not unlocked:
		if target_chapter == 5:
			_set_feedback("秘密章節尚未解鎖 — 必須先收集四個章節的調查附錄", 3.4)
		else:
			_set_feedback("第 %d 章尚未解鎖 — 請先完成前一章撤離任務" % target_chapter, 2.6)
		return
	var scene_tree := get_tree()
	scene_tree.set_meta("quarantine_difficulty", difficulty_id)
	scene_tree.set_meta("quarantine_chapter", target_chapter)
	scene_tree.set_meta("quarantine_investigation_mode", open_investigation_mode)
	scene_tree.set_meta("quarantine_autopilot", false)
	game_paused = false
	scene_tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var change_error := scene_tree.change_scene_to_file("res://main.tscn")
	if change_error != OK:
		push_error("Unable to enter Chapter %d: %s" % [target_chapter, error_string(change_error)])
		game_finished = false
		_set_feedback("第 %d 章載入失敗，請再試一次" % target_chapter, 3.0)

func get_difficulty_name() -> String:
	match difficulty_id:
		1:
			return "困難"
		2:
			return "生存"
		_:
			return "普通"

func set_difficulty(value: int) -> void:
	difficulty_id = clampi(value, 0, 2)
	get_tree().set_meta("quarantine_difficulty", difficulty_id)
	for candidate in get_tree().get_nodes_in_group("infected"):
		if is_instance_valid(candidate) and candidate.has_method("apply_difficulty"):
			candidate.call("apply_difficulty", difficulty_id)
	if is_instance_valid(hud) and hud.has_method("set_difficulty_selection"):
		hud.call("set_difficulty_selection", difficulty_id)
	_set_feedback("戰鬥難度已切換：%s" % get_difficulty_name(), 2.0)
	_update_hud()

func on_boss_activated(boss_node: Node3D) -> void:
	chapter_boss = boss_node
	chapter_boss_active = true
	if is_instance_valid(hud):
		hud.call("show_boss_health", chapter_boss_title, int(boss_node.get("health")), int(boss_node.get("max_health")), int(boss_node.get("boss_phase")))
	_set_feedback("章節 Boss 登場：%s！紅色警戒圈出現時立刻離開範圍" % chapter_boss_title, 3.4)

func on_boss_health_changed(boss_node: Node3D) -> void:
	if not chapter_boss_active or boss_node != chapter_boss or not is_instance_valid(hud):
		return
	hud.call("update_boss_health", chapter_boss_title, int(boss_node.get("health")), int(boss_node.get("max_health")), int(boss_node.get("boss_phase")))

func on_boss_phase_changed(boss_node: Node3D, phase: int) -> void:
	if not chapter_boss_active or boss_node != chapter_boss:
		return
	on_boss_health_changed(boss_node)
	match phase:
		2:
			var phase_two_message := "%s 進入第二階段：腐蝕液與高速突進！注意綠色警戒區" if (chapter_id == 2 or chapter_id == 4) else "%s 進入第二階段：衝鋒！注意側向閃避"
			_set_feedback(phase_two_message % chapter_boss_title, 2.8)
		3:
			var phase_three_message := "%s 進入最終階段：連續噴射腐蝕液與突進！" if (chapter_id == 2 or chapter_id == 4) else "%s 進入最終階段：狂暴震地與連續衝鋒！"
			_set_feedback(phase_three_message % chapter_boss_title, 3.0)

func on_boss_defeated(boss_node: Node3D) -> void:
	if boss_node != chapter_boss or chapter_boss_defeated:
		return
	chapter_boss_active = false
	chapter_boss_defeated = true
	if is_instance_valid(hud):
		hud.call("hide_boss_health")
	_create_boss_reward_cache(boss_node.global_position + Vector3(0.0, 0.0, 2.8))
	_set_feedback("%s 已擊倒！戰利品補給箱已掉落，可選擇領取後再撤離" % chapter_boss_title, 3.4)

func _create_boss_reward_cache(spawn_position: Vector3) -> void:
	if boss_reward_available or boss_reward_claimed:
		return
	var cache := Node3D.new()
	cache.name = "BossRewardCache"
	cache.position = spawn_position
	add_child(cache)
	var case_material := StandardMaterial3D.new()
	case_material.albedo_color = Color(0.15, 0.25, 0.20)
	case_material.metallic = 0.32
	case_material.roughness = 0.42
	var gold_material := StandardMaterial3D.new()
	gold_material.albedo_color = Color(0.92, 0.68, 0.27)
	gold_material.metallic = 0.62
	gold_material.roughness = 0.32
	var base := MeshInstance3D.new()
	base.name = "RewardCaseBase"
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(1.18, 0.62, 0.82)
	base.mesh = base_mesh
	base.position.y = 0.38
	base.material_override = case_material
	cache.add_child(base)
	var lid := MeshInstance3D.new()
	lid.name = "RewardCaseLid"
	var lid_mesh := BoxMesh.new()
	lid_mesh.size = Vector3(1.24, 0.16, 0.88)
	lid.mesh = lid_mesh
	lid.position.y = 0.76
	lid.material_override = gold_material
	cache.add_child(lid)
	var crest := MeshInstance3D.new()
	var crest_mesh := BoxMesh.new()
	crest_mesh.size = Vector3(0.32, 0.28, 0.08)
	crest.mesh = crest_mesh
	crest.position = Vector3(0.0, 0.47, -0.45)
	crest.material_override = gold_material
	cache.add_child(crest)
	var label := Label3D.new()
	label.name = "RewardLabel"
	label.text = "BOSS REWARD\n補給品"
	label.font_size = 34
	label.pixel_size = 0.004
	label.outline_size = 7
	label.modulate = Color(1.0, 0.83, 0.48)
	label.position = Vector3(0.0, 1.45, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cache.add_child(label)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.67, 0.25)
	glow.light_energy = 1.0
	glow.omni_range = 4.0
	glow.position.y = 1.1
	cache.add_child(glow)
	boss_reward_position = Vector3(spawn_position.x, 0.7, spawn_position.z)
	boss_reward_available = true
	interaction_points.append({
		"type": "boss_reward",
		"prompt": "開啟 Boss 戰利品補給箱",
		"position": boss_reward_position,
		"node": cache,
		"used": false
	})
	_update_hud()

func on_commander_rally(commander: Node3D) -> void:
	var buffed_count := 0
	for candidate in get_tree().get_nodes_in_group("infected"):
		var infected := candidate as Node3D
		if not is_instance_valid(infected) or bool(infected.get("is_dying")):
			continue
		if infected == commander or infected.global_position.distance_to(commander.global_position) <= 10.0:
			infected.call("receive_rally_buff", 4.5, 1.18, 1.18)
			buffed_count += 1
	_set_feedback("精英隊長發出召集！附近 %d 隻感染者獲得強化" % buffed_count, 2.6)

func on_commander_rally_interrupted() -> void:
	_set_feedback("成功打斷精英隊長的召集！", 1.8)

func toggle_backpack() -> void:
	if game_paused:
		return
	backpack_open = not backpack_open
	if is_instance_valid(hud):
		hud.call("set_backpack_open", backpack_open)
		_update_backpack_hud()

func on_supply_collected(supply_type: String, amount: int) -> bool:
	if supply_type == "medkit":
		if inventory_medkits >= 5:
			_set_feedback("醫療包已達攜帶上限（5 個）", 1.8)
			return false
		inventory_medkits += 1
		_set_feedback("已收進背包：醫療包 ×1（按 H 使用）", 2.0)
		_update_backpack_hud()
		return true
	if is_instance_valid(player) and player.has_method("apply_supply"):
		return bool(player.call("apply_supply", supply_type, amount))
	return false

func use_inventory_item(item_id: String) -> void:
	if game_paused or item_id != "medkit":
		return
	if inventory_medkits <= 0:
		_set_feedback("背包裡沒有醫療包", 1.5)
		return
	if not is_instance_valid(player) or int(player.get("health")) >= 100:
		_set_feedback("目前不需要使用醫療包", 1.5)
		return
	inventory_medkits -= 1
	var recovered := mini(35, 100 - int(player.get("health")))
	player.set("health", int(player.get("health")) + recovered)
	_set_feedback("使用醫療包，恢復 %d HP" % recovered, 2.0)
	_update_hud()
	_update_backpack_hud()

func _update_backpack_hud() -> void:
	if not is_instance_valid(hud):
		return
	var shotgun_ammo := int(player.get("ammo")) if is_instance_valid(player) else 0
	var shotgun_reserve := int(player.get("reserve_ammo")) if is_instance_valid(player) else 0
	var pistol_ammo := int(player.get("pistol_ammo")) if is_instance_valid(player) else 0
	var pistol_reserve := int(player.get("pistol_reserve_ammo")) if is_instance_valid(player) else 0
	var pulse_ammo := int(player.get("pulse_rifle_ammo")) if is_instance_valid(player) else 0
	var pulse_reserve := int(player.get("pulse_rifle_reserve_ammo")) if is_instance_valid(player) else 0
	var owns_pulse_rifle := bool(player.get("has_pulse_rifle")) if is_instance_valid(player) else false
	var owns_acid_suit := bool(player.get("has_acid_suit")) if is_instance_valid(player) else false
	var active_name := String(player.call("get_active_weapon_name")) if is_instance_valid(player) else "散彈槍"
	var active_id := String(player.get("current_weapon")) if is_instance_valid(player) else "shotgun"
	hud.call("set_backpack_data", inventory_medkits, inventory_capacity, shotgun_reserve, active_name, shotgun_ammo, pistol_ammo, pistol_reserve, active_id, has_access_card, has_emergency_fuse, pulse_ammo, pulse_reserve, owns_pulse_rifle, owns_acid_suit)

func request_interact() -> void:
	if game_finished or game_paused:
		return
	var nearest_index := _nearest_interaction_index(3.1)
	if nearest_index < 0:
		_set_feedback("沒有可互動的物品", 1.4)
		return

	var point: Dictionary = interaction_points[nearest_index]
	var item_type: String = String(point["type"])
	match item_type:
		"security_card":
			has_access_card = true
			interaction_points[nearest_index]["used"] = true
			_remove_story_prop(point)
			_open_gate(records_gate, 3.5)
			var card_message := ""
			match chapter_id:
				1:
					card_message = "取得安全門禁卡 — RECORDS 記錄室已解鎖"
				2:
					card_message = "取得研究所通行晶片 — CRYO 樣本庫已解鎖"
				3:
					card_message = "取得站務控制鑰匙 — PLATFORM 月台電源庫已解鎖"
				4:
					card_message = "取得撤離授權卡 — FUEL DEPOT 補給區已解鎖"
			_set_feedback(card_message, 3.0)
		"emergency_fuse":
			has_emergency_fuse = true
			interaction_points[nearest_index]["used"] = true
			_remove_story_prop(point)
			var fuse_message := ""
			match chapter_id:
				1:
					fuse_message = "取得備用保險絲 — 前往 GENERATOR 發電機室"
				2:
					fuse_message = "取得冷卻啟動模組 — 前往 PURGE 淨化控制室"
				3:
					fuse_message = "取得列車牽引電源 — 前往 SIGNAL CONTROL 軌道訊號室"
				4:
					fuse_message = "取得裝甲撤離車電池 — 前往 EVAC GATE CONTROL"
			_set_feedback(fuse_message, 3.0)
		"generator":
			if generator_active:
				_set_feedback("緊急控制系統已啟動", 1.8)
			elif not has_emergency_fuse:
				var missing_module := ""
				match chapter_id:
					1:
						missing_module = "發電機缺少保險絲 — 先到 RECORDS 找備用品"
					2:
						missing_module = "淨化核心缺少冷卻模組 — 先到 CRYO 樣本庫尋找"
					3:
						missing_module = "訊號控制台缺少牽引電源 — 先到 PLATFORM 月台尋找"
					4:
						missing_module = "撤離閘門缺少電池 — 先到 FUEL DEPOT 補給區尋找"
				_set_feedback(missing_module, 2.4)
			else:
				generator_active = true
				has_emergency_fuse = false
				interaction_points[nearest_index]["used"] = true
				_remove_story_prop(point)
				if is_instance_valid(chapter_boss) and chapter_boss.has_method("set_boss_unlocked"):
					chapter_boss.call("set_boss_unlocked", true)
				_restore_emergency_power()
				var intro_message := ""
				match chapter_id:
					1:
						intro_message = "發電機啟動！病房統領甦醒 — Boss 戰開始！注意紅色警戒圈"
					2:
						intro_message = "淨化核心啟動！實驗體 Ω 甦醒 — Boss 戰開始！留意綠色腐蝕警戒區與胸前核心弱點"
					3:
						intro_message = "軌道訊號解除！地鐵站暴君現身 — Boss 戰開始！注意重擊與衝鋒"
					4:
						intro_message = "地表撤離閘門啟動！變異體 Ω-Prime 甦醒 — 最終 Boss 戰開始！留意腐蝕警戒區"
				_set_feedback(intro_message, 3.8)
		"evidence_log":
			var evidence_record := _get_chapter_evidence_record()
			interaction_points[nearest_index]["used"] = true
			_remove_story_prop(point)
			chapter_evidence_found = true
			_save_chapter_evidence_found(chapter_id)
			_set_feedback("已回收本章紀錄：" + String(evidence_record.get("message", "資料已保存")), 5.5)
		"investigation_log":
			var investigation_record := _get_chapter_investigation_record(chapter_id)
			interaction_points[nearest_index]["used"] = true
			_remove_story_prop(point)
			_save_chapter_investigation_found(chapter_id)
			_set_feedback("調查附錄已封存：" + String(investigation_record.get("message", "資料已保存")), 5.5)
		"special_equipment":
			var equipment_node := point.get("node") as Node3D
			var equipment_type := String(point.get("supply_type", ""))
			if is_instance_valid(equipment_node) and is_instance_valid(player) and player.has_method("apply_supply"):
				var equipment_accepted := bool(player.call("apply_supply", equipment_type, 0))
				if equipment_accepted:
					interaction_points[nearest_index]["used"] = true
					_remove_story_prop(point)
					var equipment_feedback := "已取得電磁步槍：按 4 或 Q 切換，R 更換能量匣" if equipment_type == "pulse_rifle" else "防腐蝕模組已裝備：Ω 腐蝕液傷害降低 50%"
					_set_feedback(equipment_feedback, 3.0)
					_update_backpack_hud()
		"boss_reward":
			if boss_reward_available and not boss_reward_claimed:
				boss_reward_available = false
				boss_reward_claimed = true
				interaction_points[nearest_index]["used"] = true
				_remove_story_prop(point)
				var medkits_before := inventory_medkits
				inventory_medkits = mini(5, inventory_medkits + 1)
				var shells_before := int(player.get("reserve_ammo")) if is_instance_valid(player) else 48
				var pistol_before := int(player.get("pistol_reserve_ammo")) if is_instance_valid(player) else 72
				if is_instance_valid(player):
					player.set("reserve_ammo", mini(48, shells_before + 12))
					player.set("pistol_reserve_ammo", mini(72, pistol_before + 24))
				var medkit_text := "醫療包 +1" if inventory_medkits > medkits_before else "醫療包已滿"
				var shell_added := mini(12, 48 - shells_before)
				var pistol_added := mini(24, 72 - pistol_before)
				_set_feedback("戰利品已領取：%s、散彈 +%d、手槍彈藥 +%d" % [medkit_text, shell_added, pistol_added], 3.2)
				_update_backpack_hud()
	_update_hud()

func _route_navigation_target(final_position: Vector3, final_label: String, route_points: Array = []) -> Dictionary:
	if not is_instance_valid(player):
		return {"position": final_position, "label": final_label}

	var player_flat := Vector2(player.global_position.x, player.global_position.z)
	var final_flat := Vector2(final_position.x, final_position.z)
	# Direct objectives, or an objective already within interaction range,
	# invalidate any previous multi-waypoint route.
	if route_points.is_empty() or player_flat.distance_to(final_flat) <= 3.1:
		autopilot_route_signature = ""
		autopilot_route_waypoint_index = -1
		return {"position": final_position, "label": final_label}

	# Route progress is stateful. Re-selecting the nearest waypoint every frame
	# caused a ping-pong loop: a small combat strafe moved the survivor outside
	# the first waypoint radius, so navigation sent them backwards again.
	var route_signature := "%s|%.2f,%.2f|%d" % [final_label, final_flat.x, final_flat.y, route_points.size()]
	for route_point in route_points:
		var signature_position: Vector3 = route_point["position"]
		route_signature += "|%.2f,%.2f" % [signature_position.x, signature_position.z]

	if route_signature != autopilot_route_signature:
		autopilot_route_signature = route_signature
		autopilot_route_waypoint_index = 0
		# On a fresh route, start at the closest sensible waypoint. This also
		# supports entering a room from the far side or resuming mid-campaign.
		var nearest_waypoint_distance := INF
		var nearest_waypoint_index := 0
		for index in range(route_points.size()):
			var route_point: Dictionary = route_points[index]
			var waypoint: Vector3 = route_point["position"]
			var waypoint_distance := player_flat.distance_to(Vector2(waypoint.x, waypoint.z))
			if waypoint_distance < nearest_waypoint_distance:
				nearest_waypoint_distance = waypoint_distance
				nearest_waypoint_index = index
		autopilot_route_waypoint_index = nearest_waypoint_index
		if nearest_waypoint_distance <= 1.8:
			autopilot_route_waypoint_index += 1

	# Advance monotonically. Once a waypoint is reached, combat movement may
	# briefly carry the player away from it but must never reactivate it.
	while autopilot_route_waypoint_index < route_points.size():
		var active_route_point: Dictionary = route_points[autopilot_route_waypoint_index]
		var active_waypoint: Vector3 = active_route_point["position"]
		var active_distance := player_flat.distance_to(Vector2(active_waypoint.x, active_waypoint.z))
		if active_distance > 1.8:
			break
		autopilot_route_waypoint_index += 1

	if autopilot_route_waypoint_index < route_points.size():
		var next_route_point: Dictionary = route_points[autopilot_route_waypoint_index]
		var next_waypoint: Vector3 = next_route_point["position"]
		return {
			"position": next_waypoint,
			"label": "%s → %s" % [String(next_route_point["label"]), final_label]
		}
	return {"position": final_position, "label": final_label}


func _get_chapter_route_profile() -> Dictionary:
	match chapter_id:
		1:
			return {"card_label": "安全卡", "card_entry": "TRIAGE 入口", "card_route": "TRIAGE走廊定位", "fuse_label": "備用保險絲", "fuse_entry": "RECORDS 入口", "core_label": "發電機", "room_exit": "RECORDS 出口", "core_entry": "GENERATOR 入口", "combat_label": "隔離病房", "exit_label": "撤離點"}
		2:
			return {"card_label": "研究所通行晶片", "card_entry": "SECURITY 入口", "card_route": "SECURITY走廊定位", "fuse_label": "冷卻模組", "fuse_entry": "CRYO 入口", "core_label": "淨化核心", "room_exit": "CRYO 出口", "core_entry": "PURGE 入口", "combat_label": "收容核心", "exit_label": "緊急出口"}
		3:
			return {"card_label": "站務控制鑰匙", "card_entry": "STAFF CONTROL 入口", "card_route": "站務大廳定位", "fuse_label": "列車牽引電源", "fuse_entry": "PLATFORM 入口", "core_label": "軌道訊號控制台", "room_exit": "PLATFORM 出口", "core_entry": "SIGNAL CONTROL 入口", "combat_label": "第四月台", "exit_label": "通往地表的出口"}
		_:
			return {"card_label": "撤離授權卡", "card_entry": "COMMAND 入口", "card_route": "指揮區定位", "fuse_label": "裝甲撤離車電池", "fuse_entry": "FUEL DEPOT 入口", "core_label": "地表撤離閘門", "room_exit": "FUEL DEPOT 出口", "core_entry": "EVAC GATE CONTROL 入口", "combat_label": "最終封鎖線", "exit_label": "最終撤離點"}

func _get_navigation_target() -> Dictionary:
	if not is_instance_valid(player) or game_finished:
		return {}
	if boss_reward_available and not boss_reward_claimed:
		return {"position": boss_reward_position, "label": "Boss 戰利品"}
	var profile := _get_chapter_route_profile()
	if not has_access_card:
		var card_route: Array[Dictionary] = [
			{"position": Vector3(0.0, 0.0, 7.5), "label": String(profile.get("card_route", "走廊定位"))},
			{"position": Vector3(-5.4, 0.0, 7.5), "label": String(profile.get("card_entry", "入口"))}
		]
		return _route_navigation_target(Vector3(-9.4, 0.95, 6.7), String(profile.get("card_label", "通行卡")), card_route)
	if not has_emergency_fuse and not generator_active:
		var fuse_route: Array[Dictionary] = [
			{"position": Vector3(0.0, 0.0, 7.5), "label": "走廊定位"},
			{"position": Vector3(5.4, 0.0, 7.5), "label": String(profile.get("fuse_entry", "補給區入口"))}
		]
		return _route_navigation_target(Vector3(9.6, 0.88, 6.4), String(profile.get("fuse_label", "電源模組")), fuse_route)
	if has_emergency_fuse:
		var core_route: Array[Dictionary] = [
			{"position": Vector3(0.0, 0.0, 7.5), "label": String(profile.get("room_exit", "補給區出口"))},
			{"position": Vector3(0.0, 0.0, -8.0), "label": "中央通道"},
			{"position": Vector3(-5.4, 0.0, -8.0), "label": String(profile.get("core_entry", "控制室入口"))}
		]
		return _route_navigation_target(Vector3(-8.4, 0.82, -7.7), String(profile.get("core_label", "控制台")), core_route)
	if generator_active and remaining_infected > 0:
		var nearest_infected: Node3D
		var nearest_distance_squared := INF
		for candidate in get_tree().get_nodes_in_group("infected"):
			if not is_instance_valid(candidate) or not candidate is Node3D or bool(candidate.get("is_dying")):
				continue
			var infected_node := candidate as Node3D
			var distance_squared := player.global_position.distance_squared_to(infected_node.global_position)
			if distance_squared < nearest_distance_squared:
				nearest_distance_squared = distance_squared
				nearest_infected = infected_node
		if is_instance_valid(nearest_infected):
			return {"position": nearest_infected.global_position, "label": "最近感染者"}
		return {"position": Vector3(0.0, 0.0, -15.8), "label": String(profile.get("combat_label", "封鎖區"))}
	if generator_active and remaining_infected <= 0:
		return {"position": Vector3(0.0, 1.0, -21.3), "label": String(profile.get("exit_label", "撤離點"))}
	return {}
func _update_navigation_hint() -> void:
	if not is_instance_valid(hud) or not is_instance_valid(player):
		return
	var target_info := _get_navigation_target()
	if target_info.is_empty():
		hud.call("set_navigation_hint", "")
		return

	var target_position: Vector3 = target_info["position"]
	var direction := target_position - player.global_position
	direction.y = 0.0
	var distance := direction.length()
	var arrow := "●"
	var movement_hint := ""
	if distance > 1.8:
		var world_direction := direction / distance
		var camera_forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
		var camera_right := Vector3(cos(camera_yaw), 0.0, sin(camera_yaw))
		var relative_angle := atan2(world_direction.dot(camera_right), world_direction.dot(camera_forward))
		var direction_index := roundi(relative_angle / (PI / 4.0))
		var arrows: Array[String] = ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
		arrow = arrows[posmod(direction_index, arrows.size())]
		match arrow:
			"←":
				movement_hint = "  A / 搖桿左移"
			"→":
				movement_hint = "  D / 搖桿右移"
			"↖":
				movement_hint = "  W+A"
			"↗":
				movement_hint = "  W+D"
			"↙":
				movement_hint = "  S+A"
			"↘":
				movement_hint = "  S+D"
	var target_label := String(target_info["label"])
	var hint := "導航  %s  %s  %dm%s" % [arrow, target_label, roundi(distance), movement_hint]
	if distance <= 1.8:
		hint = "導航  ●  已抵達附近：%s" % target_label
	hud.call("set_navigation_hint", hint)


func _nearest_interaction_index(max_distance: float) -> int:
	if not is_instance_valid(player):
		return -1
	var best_index := -1
	var best_distance := max_distance
	for index in range(interaction_points.size()):
		var point: Dictionary = interaction_points[index]
		if bool(point.get("used", false)):
			continue
		var item_position: Vector3 = point["position"]
		var delta := player.global_position - item_position
		var horizontal_distance := Vector2(delta.x, delta.z).length()
		if horizontal_distance <= best_distance and absf(delta.y) <= 2.0:
			best_distance = horizontal_distance
			best_index = index
	return best_index

func _remove_story_prop(point: Dictionary) -> void:
	var prop := point.get("node") as Node3D
	if is_instance_valid(prop):
		var tween := create_tween()
		tween.tween_property(prop, "scale", Vector3.ZERO, 0.16)
		tween.finished.connect(prop.queue_free)

func on_player_reload_feedback(message: String) -> void:
	_set_feedback(message, 2.2)

func _setup_input_actions() -> void:
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_left", KEY_LEFT)
	_add_key_action("move_right", KEY_D)
	_add_key_action("move_right", KEY_RIGHT)
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_forward", KEY_UP)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_back", KEY_DOWN)
	_add_key_action("interact", KEY_E)
	_add_key_action("crouch", KEY_CTRL)
	_add_key_action("dodge", KEY_ALT)
	_add_mouse_action("fire", MOUSE_BUTTON_LEFT)
	_add_key_action("reload", KEY_R)

func _add_key_action(action: String, key: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var input_event := InputEventKey.new()
	input_event.physical_keycode = key
	var already_added := false
	for existing in InputMap.action_get_events(action):
		if existing is InputEventKey and existing.physical_keycode == key:
			already_added = true
			break
	if not already_added:
		InputMap.action_add_event(action, input_event)

func _add_mouse_action(action: String, button: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var input_event := InputEventMouseButton.new()
	input_event.button_index = button
	if InputMap.action_get_events(action).is_empty():
		InputMap.action_add_event(action, input_event)

func _build_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	match chapter_id:
		2:
			environment.background_color = Color(0.014, 0.022, 0.034)
			environment.ambient_light_color = Color(0.52, 0.69, 0.78)
			environment.ambient_light_energy = 1.12
			environment.fog_light_color = Color(0.24, 0.40, 0.48)
			environment.fog_density = 0.0032
		3:
			environment.background_color = Color(0.018, 0.030, 0.048)
			environment.ambient_light_color = Color(0.48, 0.68, 0.78)
			environment.ambient_light_energy = 1.16
			environment.fog_light_color = Color(0.20, 0.42, 0.58)
			environment.fog_density = 0.0030
		4:
			environment.background_color = Color(0.16, 0.11, 0.075)
			environment.ambient_light_color = Color(0.78, 0.65, 0.48)
			environment.ambient_light_energy = 1.18
			environment.fog_light_color = Color(0.58, 0.39, 0.24)
			environment.fog_density = 0.0018
		5:
			environment.background_color = Color(0.018, 0.014, 0.035)
			environment.ambient_light_color = Color(0.48, 0.52, 0.72)
			environment.ambient_light_energy = 0.90
			environment.fog_light_color = Color(0.22, 0.19, 0.46)
			environment.fog_density = 0.0034
		_:
			environment.background_color = Color(0.022, 0.030, 0.032)
			environment.ambient_light_color = Color(0.68, 0.74, 0.71)
			environment.ambient_light_energy = 1.22
			environment.fog_light_color = Color(0.37, 0.45, 0.42)
			environment.fog_density = 0.0026
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.glow_enabled = true
	environment.glow_intensity = 0.18
	environment.glow_bloom = 0.025
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.04
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 0.90
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -25.0, 0.0)
	match chapter_id:
		2:
			sun.light_color = Color(0.56, 0.76, 0.90)
			sun.light_energy = 0.62
		3:
			sun.light_color = Color(0.42, 0.72, 0.94)
			sun.light_energy = 0.58
		4:
			sun.light_color = Color(1.0, 0.72, 0.42)
			sun.light_energy = 0.92
		5:
			sun.light_color = Color(0.54, 0.56, 0.92)
			sun.light_energy = 0.38
		_:
			sun.light_color = Color(0.78, 0.88, 0.84)
			sun.light_energy = 0.68
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 42.0
	add_child(sun)
func _build_chapter_layout() -> void:
	match chapter_id:
		2:
			_build_research_lab_layout()
			return
		3:
			_build_transit_station_layout()
			return
		4:
			_build_surface_evacuation_layout()
			return
		5:
			_build_secret_facility_layout()
			return
	var floor_material := Color(0.17, 0.19, 0.18)
	var wall_material := Color(0.105, 0.13, 0.13)
	var trim_material := Color(0.25, 0.28, 0.25)
	var dark_material := Color(0.045, 0.06, 0.06)

	_make_box("Hospital floor", Vector3(31.0, 0.5, 46.0), Vector3(0.0, -0.25, -0.75), floor_material)
	_make_box("Outer west wall", Vector3(0.55, 4.2, 46.0), Vector3(-15.5, 2.1, -0.75), wall_material)
	_make_box("Outer east wall", Vector3(0.55, 4.2, 46.0), Vector3(15.5, 2.1, -0.75), wall_material)
	_make_box("Outer entrance wall", Vector3(31.0, 4.2, 0.55), Vector3(0.0, 2.1, 22.25), wall_material)
	_make_box("Outer quarantine wall", Vector3(31.0, 4.2, 0.55), Vector3(0.0, 2.1, -23.75), wall_material)

	# A continuous ceiling closes the black void above the corridor and gives
	# the fluorescent fixtures a real architectural mounting surface.
	_make_box("Hospital corridor ceiling", Vector3(31.0, 0.30, 46.0), Vector3(0.0, 4.32, -0.75), Color(0.055, 0.070, 0.073), false)
	_make_box("Ceiling central service spine", Vector3(1.45, 0.10, 45.0), Vector3(0.0, 4.105, -0.75), Color(0.075, 0.095, 0.092), false)

	# Hospital wall cladding, protective bump rails and floor tile joints.
	for side_x in [-3.16, 3.16]:
		_make_box("Corridor lower wall cladding", Vector3(0.075, 0.78, 40.0), Vector3(side_x, 0.52, -0.75), Color(0.13, 0.17, 0.16), false)
		_make_box("Corridor mid wall rail", Vector3(0.10, 0.075, 40.0), Vector3(side_x, 1.10, -0.75), Color(0.29, 0.34, 0.30), false)
		_make_box("Corridor upper wall trim", Vector3(0.075, 0.10, 40.0), Vector3(side_x, 2.72, -0.75), Color(0.20, 0.27, 0.24), false)
		_make_box("Corridor floor skirting", Vector3(0.11, 0.18, 40.0), Vector3(side_x, 0.10, -0.75), Color(0.075, 0.095, 0.092), false)
	for z_joint in range(-21, 23, 3):
		_make_box("Floor tile expansion joint", Vector3(6.25, 0.008, 0.018), Vector3(0.0, 0.006, float(z_joint)), Color(0.12, 0.145, 0.14), false)
	for x_joint in [-2.4, -1.2, 0.0, 1.2, 2.4]:
		_make_box("Floor tile guide seam", Vector3(0.016, 0.008, 43.0), Vector3(x_joint, 0.006, -0.75), Color(0.145, 0.16, 0.15), false)

	# The long central corridor is divided from four explorable clinical areas.
	for side_x in [-3.4, 3.4]:
		_make_box("Partition north %s" % side_x, Vector3(0.38, 3.8, 10.6), Vector3(side_x, 1.9, 15.0), wall_material)
		_make_box("Partition middle %s" % side_x, Vector3(0.38, 3.8, 11.6), Vector3(side_x, 1.9, -0.2), wall_material)
		_make_box("Partition south %s" % side_x, Vector3(0.38, 3.8, 10.8), Vector3(side_x, 1.9, -15.2), wall_material)
		_make_box("Partition trim %s" % side_x, Vector3(0.46, 0.12, 32.0), Vector3(side_x, 3.76, -0.8), trim_material)
		_make_box("Wing room divider %s" % side_x, Vector3(11.4, 3.5, 0.38), Vector3(side_x * 2.78, 1.75, 1.35), wall_material)

	# Door frames at the room connections.
	_create_arch(-3.4, 7.5, trim_material)
	_create_arch(-3.4, -8.0, trim_material)
	_create_arch(3.4, -8.0, trim_material)
	records_gate = _create_gate("RecordsSecurityGate", Vector3(3.4, 1.55, 7.5), Vector3(0.34, 3.1, 3.55), Color(0.26, 0.34, 0.31))
	exit_gate = _create_gate("QuarantineShutter", Vector3(0.0, 1.6, -19.0), Vector3(6.75, 3.2, 0.35), Color(0.28, 0.32, 0.30))

	# Entrance lobby and reception.
	_make_box("Reception counter", Vector3(4.8, 1.15, 0.85), Vector3(-8.8, 0.58, 16.6), Color(0.23, 0.25, 0.22), false)
	_make_box("Reception counter top", Vector3(5.0, 0.12, 0.95), Vector3(-8.8, 1.18, 16.6), Color(0.36, 0.34, 0.27), false)
	_make_box("Lobby bench", Vector3(3.0, 0.42, 0.62), Vector3(7.5, 0.48, 17.0), dark_material, false)
	_make_box("Lobby bench back", Vector3(3.0, 0.65, 0.18), Vector3(7.5, 0.88, 17.25), trim_material, false)
	_make_room_sign("RECEPTION  /  入院大廳", Vector3(0.0, 3.2, 19.4), Color(0.76, 0.85, 0.78))

	# Nurse station / triage wing.
	_make_room_sign("TRIAGE  /  護理站", Vector3(-9.0, 3.0, 11.7), Color(0.75, 0.86, 0.78))
	_add_bed(Vector3(-10.4, 0.0, 10.0), Color(0.56, 0.62, 0.57))
	_add_bed(Vector3(-6.7, 0.0, 10.0), Color(0.48, 0.56, 0.54))
	_add_desk(Vector3(-9.0, 0.0, 5.0), Color(0.25, 0.22, 0.17))
	_add_medicine_cabinet(Vector3(-13.6, 0.0, 6.1), Vector3(0.0, 90.0, 0.0))
	_make_box("Triage wall monitor", Vector3(1.15, 0.72, 0.12), Vector3(-12.4, 2.0, 11.6), Color(0.04, 0.12, 0.12), false)
	_add_point_light(Vector3(-9.0, 3.3, 8.0), Color(0.55, 0.82, 0.71), 1.25, 7.0)

	# Records room: keycard opens this room; emergency fuse is inside.
	_make_room_sign("RECORDS  /  病歷檔案室", Vector3(9.0, 3.0, 11.7), Color(0.79, 0.83, 0.66))
	_add_desk(Vector3(8.0, 0.0, 10.2), Color(0.20, 0.22, 0.20))
	_add_desk(Vector3(11.0, 0.0, 6.2), Color(0.24, 0.21, 0.16))
	_make_box("Records shelves A", Vector3(0.60, 2.1, 3.5), Vector3(13.5, 1.05, 8.0), dark_material, false)
	_make_box("Records shelves B", Vector3(0.60, 2.1, 3.5), Vector3(13.5, 1.05, 12.4), dark_material, false)
	_add_point_light(Vector3(9.0, 3.3, 8.0), Color(0.76, 0.79, 0.62), 1.05, 6.5)

	# Generator and maintenance wing.
	_make_room_sign("GENERATOR  /  發電機室", Vector3(-9.0, 3.0, -3.7), Color(0.87, 0.66, 0.43))
	_make_box("Generator body", Vector3(2.4, 1.55, 1.45), Vector3(-10.7, 0.78, -9.4), Color(0.20, 0.24, 0.22), false)
	_make_box("Generator control panel", Vector3(0.85, 1.25, 0.22), Vector3(-8.5, 0.95, -9.35), Color(0.12, 0.17, 0.16), false)
	_make_box("Generator warning stripe", Vector3(2.2, 0.14, 1.5), Vector3(-10.7, 1.58, -9.4), Color(0.60, 0.40, 0.12), false)
	_make_box("Maintenance shelf", Vector3(0.55, 1.9, 2.8), Vector3(-13.4, 0.95, -7.1), dark_material, false)
	_add_point_light(Vector3(-9.0, 3.3, -8.0), Color(0.82, 0.45, 0.26), 1.0, 6.0)

	# Storage wing: ammunition and cover.
	_make_room_sign("SUPPLY  /  補給倉庫", Vector3(9.0, 3.0, -3.7), Color(0.76, 0.80, 0.60))
	_make_box("Storage crate A", Vector3(1.7, 1.15, 1.45), Vector3(8.7, 0.58, -10.0), Color(0.22, 0.27, 0.21), false)
	_make_box("Storage crate B", Vector3(1.3, 0.90, 1.15), Vector3(11.4, 0.45, -5.2), Color(0.27, 0.24, 0.18), false)
	_make_box("Storage rack", Vector3(0.6, 2.2, 3.6), Vector3(13.6, 1.1, -8.0), dark_material, false)
	_add_point_light(Vector3(9.0, 3.3, -8.0), Color(0.64, 0.78, 0.54), 1.1, 6.5)

	# Quarantine ward and final exit corridor.
	_make_room_sign("QUARANTINE WARD  /  隔離病房", Vector3(0.0, 3.35, -13.2), Color(0.82, 0.38, 0.29))
	_add_bed(Vector3(-1.8, 0.0, -15.8), Color(0.43, 0.48, 0.45))
	_add_bed(Vector3(1.8, 0.0, -15.8), Color(0.42, 0.47, 0.44))
	_make_box("Isolation curtain rail", Vector3(5.5, 0.12, 0.12), Vector3(0.0, 2.6, -14.6), trim_material, false)
	# Split the privacy curtain to preserve a clear central emergency passage.
	_make_box("Isolation curtain left", Vector3(1.85, 2.35, 0.09), Vector3(-1.625, 1.35, -14.7), Color(0.16, 0.23, 0.22), false)
	_make_box("Isolation curtain right", Vector3(1.85, 2.35, 0.09), Vector3(1.625, 1.35, -14.7), Color(0.16, 0.23, 0.22), false)
	_add_point_light(Vector3(0.0, 3.2, -16.0), Color(0.88, 0.24, 0.16), 1.4, 8.0)
	_add_point_light(Vector3(0.0, 3.2, 20.0), Color(0.55, 0.78, 0.68), 1.35, 9.0)

	# Recessed fluorescent light units with dark housings and soft mint diffusers.
	for z_pos in [17.0, 11.0, 2.0, -5.0, -12.0, -17.0]:
		_make_box("Fluorescent light housing", Vector3(2.05, 0.10, 0.72), Vector3(0.0, 3.98, z_pos), Color(0.025, 0.038, 0.040), false)
		_make_emissive_box("Fluorescent diffuser", Vector3(1.78, 0.035, 0.48), Vector3(0.0, 3.915, z_pos), Color(0.60, 0.91, 0.80), 1.8)
		_add_point_light(Vector3(0.0, 3.32, z_pos), Color(0.58, 0.88, 0.75), 1.08, 8.5)

	# Small room-number and emergency-direction signs make the corridor readable.
	_make_room_sign("01  /  TRIAGE", Vector3(-3.00, 2.55, 8.7), Color(0.60, 0.94, 0.78))
	_make_room_sign("02  /  RECORDS", Vector3(3.00, 2.55, 8.7), Color(0.88, 0.83, 0.58))
	_make_room_sign("03  /  GENERATOR", Vector3(-3.00, 2.55, -4.2), Color(0.94, 0.63, 0.39))
	_make_room_sign("04  /  SUPPLY", Vector3(3.00, 2.55, -4.2), Color(0.70, 0.90, 0.57))
	_make_room_sign("EXIT  →", Vector3(0.0, 3.20, -17.8), Color(0.96, 0.36, 0.27))
	# Bright floor guides make both left-side objective rooms easier to locate.
	_make_emissive_box("TRIAGE objective floor guide", Vector3(5.4, 0.018, 0.12), Vector3(-6.35, 0.022, 7.5), Color(0.22, 0.88, 0.64), 1.0)
	_make_emissive_box("GENERATOR objective floor guide", Vector3(5.4, 0.018, 0.12), Vector3(-6.35, 0.022, -8.0), Color(0.98, 0.62, 0.24), 1.0)

	# Scattered blood smears and warning marks.
	_make_box("Blood smear A", Vector3(1.1, 0.012, 0.42), Vector3(-1.2, 0.012, 3.0), Color(0.22, 0.035, 0.028), false)
	_make_box("Blood smear B", Vector3(0.75, 0.012, 0.26), Vector3(0.95, 0.013, -12.2), Color(0.25, 0.04, 0.026), false)
	_make_box("Hazard stripe", Vector3(5.8, 0.018, 0.14), Vector3(0.0, 0.016, -18.0), Color(0.62, 0.38, 0.10), false)
	_decorate_hospital_environment()

func _build_extended_chapter_shell(prefix: String, floor_color: Color, wall_color: Color, trim_color: Color, gate_color: Color, include_roof: bool) -> void:
	_make_box("%s floor" % prefix, Vector3(31.0, 0.5, 46.0), Vector3(0.0, -0.25, -0.75), floor_color)
	_make_box("%s west wall" % prefix, Vector3(0.55, 4.2, 46.0), Vector3(-15.5, 2.1, -0.75), wall_color)
	_make_box("%s east wall" % prefix, Vector3(0.55, 4.2, 46.0), Vector3(15.5, 2.1, -0.75), wall_color)
	_make_box("%s entrance wall" % prefix, Vector3(31.0, 4.2, 0.55), Vector3(0.0, 2.1, 22.25), wall_color)
	_make_box("%s far wall" % prefix, Vector3(31.0, 4.2, 0.55), Vector3(0.0, 2.1, -23.75), wall_color)
	if include_roof:
		_make_box("%s overhead roof" % prefix, Vector3(31.0, 0.30, 46.0), Vector3(0.0, 4.32, -0.75), wall_color.darkened(0.30), false)
	for side_x in [-3.4, 3.4]:
		_make_box("%s north partition" % prefix, Vector3(0.38, 3.8, 10.6), Vector3(side_x, 1.9, 15.0), wall_color)
		_make_box("%s middle partition" % prefix, Vector3(0.38, 3.8, 11.6), Vector3(side_x, 1.9, -0.2), wall_color)
		_make_box("%s south partition" % prefix, Vector3(0.38, 3.8, 10.8), Vector3(side_x, 1.9, -15.2), wall_color)
		_make_box("%s partition cap" % prefix, Vector3(0.46, 0.12, 32.0), Vector3(side_x, 3.76, -0.8), trim_color, false)
		_make_box("%s room divider" % prefix, Vector3(11.4, 3.5, 0.38), Vector3(side_x * 2.78, 1.75, 1.35), wall_color)
	_create_arch(-3.4, 7.5, trim_color)
	_create_arch(-3.4, -8.0, trim_color)
	_create_arch(3.4, -8.0, trim_color)
	records_gate = _create_gate("%s AccessGate" % prefix, Vector3(3.4, 1.55, 7.5), Vector3(0.34, 3.1, 3.55), gate_color)
	exit_gate = _create_gate("%s ExtractionGate" % prefix, Vector3(0.0, 1.6, -19.0), Vector3(6.75, 3.2, 0.35), gate_color)

func _build_transit_station_layout() -> void:
	var floor_color := Color(0.12, 0.16, 0.18)
	var wall_color := Color(0.055, 0.09, 0.12)
	var trim_color := Color(0.20, 0.42, 0.48)
	var amber := Color(1.0, 0.58, 0.20)
	var cyan := Color(0.22, 0.84, 0.96)
	_build_extended_chapter_shell("Transit station", floor_color, wall_color, trim_color, Color(0.12, 0.38, 0.48), true)
	_make_room_sign("CENTRAL CONCOURSE  /  中央轉運大廳", Vector3(0.0, 3.2, 19.3), Color(0.66, 0.88, 0.96))
	_make_box("Ticket service counter", Vector3(5.0, 1.1, 0.82), Vector3(-8.8, 0.58, 16.6), Color(0.12, 0.22, 0.27), false)
	_make_box("Ticket service display", Vector3(2.2, 0.72, 0.08), Vector3(-8.8, 1.58, 16.12), Color(0.03, 0.28, 0.36), false)
	_make_emissive_box("Ticket display glow", Vector3(1.45, 0.06, 0.025), Vector3(-8.8, 1.48, 16.05), cyan, 1.8)
	_make_room_sign("STAFF CONTROL  /  站務控制室", Vector3(-9.0, 3.0, 11.7), cyan)
	_make_box("Station master desk", Vector3(3.0, 0.82, 0.9), Vector3(-9.0, 0.45, 10.0), Color(0.10, 0.19, 0.24), false)
	_add_wall_monitor(Vector3(-13.9, 2.05, 11.1), cyan)
	for index in range(3):
		_make_box("Station data console", Vector3(0.62, 1.65, 0.58), Vector3(-13.7 + float(index) * 1.0, 0.82, 6.2), Color(0.07, 0.14, 0.18), false)
		_make_emissive_box("Station console indicator", Vector3(0.26, 0.045, 0.025), Vector3(-13.7 + float(index) * 1.0, 1.38, 5.88), cyan, 1.5)
	_make_room_sign("PLATFORM  /  月台與電源庫", Vector3(9.0, 3.0, 11.7), Color(0.96, 0.72, 0.40))
	_make_box("Platform luggage stack A", Vector3(1.25, 0.9, 1.0), Vector3(8.4, 0.45, 10.0), Color(0.26, 0.22, 0.16), false)
	_make_box("Platform luggage stack B", Vector3(1.1, 0.75, 0.9), Vector3(11.2, 0.38, 7.0), Color(0.20, 0.25, 0.27), false)
	_add_sample_tank(Vector3(13.2, 0.0, 14.0), amber)
	_add_point_light(Vector3(9.0, 3.3, 8.0), Color(1.0, 0.60, 0.28), 1.25, 7.0)
	_make_room_sign("SIGNAL CONTROL  /  軌道訊號室", Vector3(-9.0, 3.0, -3.7), amber)
	_make_box("Rail signal relay cabinet", Vector3(2.5, 1.8, 0.75), Vector3(-10.8, 0.9, -9.4), Color(0.09, 0.16, 0.19), false)
	_make_box("Rail signal relay panel", Vector3(0.84, 1.0, 0.08), Vector3(-8.8, 1.10, -9.02), Color(0.23, 0.12, 0.06), false)
	_make_emissive_box("Rail signal warning", Vector3(0.58, 0.05, 0.03), Vector3(-8.8, 1.62, -8.96), amber, 1.8)
	_add_point_light(Vector3(-9.0, 3.3, -8.0), Color(1.0, 0.48, 0.18), 1.15, 7.0)
	_make_room_sign("MAINTENANCE  /  維修倉", Vector3(9.0, 3.0, -3.7), Color(0.70, 0.84, 0.88))
	for index in range(3):
		_make_box("Maintenance tool chest", Vector3(0.95, 0.75, 0.72), Vector3(8.0 + float(index) * 1.6, 0.38, -9.4), Color(0.16, 0.25, 0.29), false)
	_add_medical_cart(Vector3(13.1, 0.0, -12.0), Color(0.20, 0.52, 0.66))
	_make_room_sign("PLATFORM  /  TRACK 04", Vector3(0.0, 3.35, -13.1), Color(0.98, 0.48, 0.23))
	_make_box("Platform safety stripe", Vector3(7.0, 0.02, 0.18), Vector3(0.0, 0.02, -17.6), amber, false)
	for rail_x in [-2.45, 2.45]:
		_make_box("Track rail", Vector3(0.12, 0.20, 42.0), Vector3(rail_x, 0.08, -0.75), Color(0.34, 0.42, 0.46), false)
	for z_pos in [17.0, 10.0, 2.0, -6.0, -13.0]:
		_make_emissive_box("Transit ceiling light", Vector3(1.85, 0.035, 0.42), Vector3(0.0, 4.08, z_pos), cyan, 1.7)
		_add_point_light(Vector3(0.0, 3.45, z_pos), Color(0.25, 0.72, 0.94), 1.05, 8.0)
	_make_room_sign("01 / STAFF", Vector3(-3.0, 2.55, 8.7), cyan)
	_make_room_sign("02 / PLATFORM", Vector3(3.0, 2.55, 8.7), amber)
	_make_room_sign("03 / SIGNAL", Vector3(-3.0, 2.55, -4.2), amber)
	_make_room_sign("04 / MAINTENANCE", Vector3(3.0, 2.55, -4.2), Color(0.70, 0.84, 0.88))
	_make_room_sign("EXIT  →  SURFACE", Vector3(0.0, 3.20, -17.8), Color(0.98, 0.44, 0.22))
	_decorate_transit_station_environment()

func _decorate_transit_station_environment() -> void:
	_add_ceiling_pipe_bundle(Vector3(0.0, 3.64, -0.75), 42.0, Color(0.18, 0.56, 0.72))
	_add_caution_light(Vector3(-3.1, 2.35, 16.8), Color(0.20, 0.78, 0.96))
	_add_caution_light(Vector3(3.1, 2.35, -10.5), Color(0.98, 0.46, 0.15))
	_add_wall_monitor(Vector3(-14.45, 2.05, 12.1), Color(0.18, 0.78, 0.96))
	_add_wall_monitor(Vector3(14.45, 2.05, -4.2), Color(1.0, 0.55, 0.18))
	for index in range(4):
		var signal_root := _detail_root("Transit signal cabinet detail", Vector3(-14.4 + float(index) * 0.72, 0.0, -13.8))
		_detail_box(signal_root, "Signal relay housing", Vector3(0.52, 1.65, 0.55), Vector3.ZERO, Color(0.07, 0.15, 0.20), 0.58)
		_detail_box(signal_root, "Signal relay status", Vector3(0.22, 0.06, 0.025), Vector3(0.0, 0.43, -0.29), Color(0.98, 0.44, 0.16), 0.0, 1.7)

func _build_surface_evacuation_layout() -> void:
	var floor_color := Color(0.22, 0.22, 0.19)
	var wall_color := Color(0.16, 0.17, 0.15)
	var trim_color := Color(0.46, 0.36, 0.22)
	var orange := Color(1.0, 0.48, 0.16)
	var green := Color(0.46, 0.80, 0.48)
	_build_extended_chapter_shell("Surface evacuation", floor_color, wall_color, trim_color, Color(0.48, 0.30, 0.16), false)
	_make_room_sign("EVACUATION ASSEMBLY  /  地表撤離集合區", Vector3(0.0, 3.2, 19.3), Color(1.0, 0.76, 0.48))
	_make_box("Command tent body", Vector3(5.2, 2.0, 2.0), Vector3(-8.8, 1.0, 16.0), Color(0.20, 0.28, 0.21), false)
	_make_box("Command tent roof", Vector3(5.6, 0.22, 2.4), Vector3(-8.8, 2.08, 16.0), Color(0.36, 0.42, 0.26), false)
	_make_box("Command terminal", Vector3(2.4, 0.9, 0.65), Vector3(-8.8, 0.48, 10.0), Color(0.09, 0.15, 0.13), false)
	_add_wall_monitor(Vector3(-13.8, 2.0, 11.4), green)
	_make_room_sign("COMMAND  /  撤離指揮所", Vector3(-9.0, 3.0, 11.7), green)
	_make_box("Command map table", Vector3(2.8, 0.85, 1.05), Vector3(-9.5, 0.46, 6.0), Color(0.18, 0.22, 0.16), false)
	_make_room_sign("FUEL DEPOT  /  裝甲撤離車補給區", Vector3(9.0, 3.0, 11.7), orange)
	_make_box("Armored shuttle silhouette", Vector3(3.8, 1.35, 1.8), Vector3(9.0, 0.72, 8.5), Color(0.17, 0.22, 0.20), false)
	_make_box("Armored shuttle cabin", Vector3(1.8, 0.8, 1.45), Vector3(9.0, 1.72, 8.5), Color(0.29, 0.34, 0.29), false)
	_make_emissive_box("Shuttle status light", Vector3(0.32, 0.06, 0.04), Vector3(9.0, 2.15, 7.72), green, 1.8)
	_make_room_sign("EVAC GATE CONTROL  /  閘門控制站", Vector3(-9.0, 3.0, -3.7), orange)
	_make_box("Evac control generator", Vector3(2.7, 1.55, 1.4), Vector3(-10.7, 0.78, -9.4), Color(0.18, 0.19, 0.16), false)
	_make_box("Evac control panel", Vector3(0.85, 1.2, 0.20), Vector3(-8.5, 0.92, -9.35), Color(0.24, 0.12, 0.06), false)
	_make_emissive_box("Evac control status", Vector3(0.58, 0.06, 0.03), Vector3(-8.5, 1.55, -9.22), orange, 1.8)
	_make_room_sign("SUPPLY POINT  /  野戰補給站", Vector3(9.0, 3.0, -3.7), Color(0.80, 0.78, 0.54))
	for index in range(3):
		_make_box("Field supply crate", Vector3(1.0, 0.82, 0.82), Vector3(8.0 + float(index) * 1.7, 0.42, -9.2), Color(0.25, 0.28, 0.20), false)
	_make_room_sign("LAST CHECKPOINT  /  最終封鎖線", Vector3(0.0, 3.35, -13.1), Color(1.0, 0.40, 0.22))
	_make_box("Checkpoint concrete barrier left", Vector3(1.25, 0.92, 0.55), Vector3(-2.7, 0.46, -15.2), Color(0.35, 0.34, 0.28), false)
	_make_box("Checkpoint concrete barrier right", Vector3(1.25, 0.92, 0.55), Vector3(2.7, 0.46, -15.2), Color(0.35, 0.34, 0.28), false)
	_make_emissive_box("Checkpoint hazard stripe", Vector3(5.8, 0.025, 0.16), Vector3(0.0, 0.02, -18.0), orange, 1.5)
	for z_pos in [17.0, 10.0, 2.0, -6.0, -13.0]:
		_add_caution_light(Vector3(-3.08, 2.35, z_pos), orange if int(z_pos) < 0 else green)
		_add_caution_light(Vector3(3.08, 2.35, z_pos), orange if int(z_pos) < 0 else green)
	_make_room_sign("01 / COMMAND", Vector3(-3.0, 2.55, 8.7), green)
	_make_room_sign("02 / FUEL", Vector3(3.0, 2.55, 8.7), orange)
	_make_room_sign("03 / EVAC GATE", Vector3(-3.0, 2.55, -4.2), orange)
	_make_room_sign("04 / FIELD SUPPLY", Vector3(3.0, 2.55, -4.2), Color(0.80, 0.78, 0.54))
	_make_room_sign("FINAL EVAC  →", Vector3(0.0, 3.20, -17.8), Color(1.0, 0.45, 0.18))
	_decorate_surface_evacuation_environment()

func _decorate_surface_evacuation_environment() -> void:
	_add_caution_light(Vector3(-3.1, 2.35, 16.8), Color(0.48, 0.86, 0.50))
	_add_caution_light(Vector3(3.1, 2.35, -10.5), Color(1.0, 0.42, 0.14))
	_add_wall_monitor(Vector3(-14.35, 2.0, 12.0), Color(0.48, 0.86, 0.50))
	_add_wall_monitor(Vector3(-14.35, 2.0, -4.6), Color(1.0, 0.42, 0.14))
	for index in range(5):
		var barrier_root := _detail_root("Surface checkpoint sandbag detail", Vector3(5.2 + float(index) * 1.25, 0.0, -15.8))
		_detail_box(barrier_root, "Sandbag stack", Vector3(0.84, 0.48, 0.46), Vector3.ZERO, Color(0.36, 0.34, 0.25))
		_detail_box(barrier_root, "Sandbag top layer", Vector3(0.72, 0.24, 0.42), Vector3(0.0, 0.34, 0.0), Color(0.42, 0.39, 0.29))


func _build_secret_facility_layout() -> void:
	var floor_color := Color(0.075, 0.080, 0.125)
	var wall_color := Color(0.035, 0.040, 0.075)
	var trim_color := Color(0.24, 0.25, 0.42)
	var violet := Color(0.68, 0.52, 1.0)
	var cyan := Color(0.25, 0.88, 0.98)
	var amber := Color(0.98, 0.63, 0.28)
	var dark := Color(0.018, 0.024, 0.050)
	_build_extended_chapter_shell("Director black-site", floor_color, wall_color, trim_color, Color(0.28, 0.24, 0.52), true)
	_make_room_sign("DIRECTOR BLACK SITE  /  研究主管秘密設施", Vector3(0.0, 3.2, 19.3), violet)

	_make_room_sign("IDENTITY CONTROL  /  身分授權室", Vector3(-9.0, 3.0, 11.7), cyan)
	_make_box("Director authorization desk", Vector3(3.4, 0.88, 1.0), Vector3(-9.0, 0.46, 9.8), dark, false)
	_make_box("Authorization console", Vector3(1.5, 0.72, 0.10), Vector3(-9.0, 1.22, 9.22), Color(0.035, 0.10, 0.22), false)
	_make_emissive_box("Authorization identity strip", Vector3(0.95, 0.055, 0.025), Vector3(-9.0, 1.26, 9.15), cyan, 2.0)
	_add_wall_monitor(Vector3(-13.9, 2.05, 11.0), violet)
	for index in range(3):
		_make_box("Identity token rack", Vector3(0.48, 1.65, 0.62), Vector3(-13.5 + float(index) * 0.85, 0.82, 6.2), dark, false)
		_make_emissive_box("Identity token light", Vector3(0.24, 0.045, 0.025), Vector3(-13.5 + float(index) * 0.85, 1.42, 5.88), cyan, 1.5)

	_make_room_sign("PRE-INCIDENT SPECIMENS  /  事前樣本庫", Vector3(9.0, 3.0, 11.7), violet)
	for pod_index in range(3):
		var pod_x := 7.0 + float(pod_index) * 2.4
		_add_sample_tank(Vector3(pod_x, 0.0, 8.6), violet if pod_index == 2 else cyan)
		_make_emissive_box("Specimen pod floor marker", Vector3(1.05, 0.025, 0.08), Vector3(pod_x, 0.02, 7.35), violet, 1.1)

	_make_room_sign("POWER RELAY  /  深層供電站", Vector3(-9.0, 3.0, -3.7), amber)
	_make_box("Black-site power unit", Vector3(2.8, 1.6, 1.45), Vector3(-10.7, 0.80, -9.4), Color(0.10, 0.11, 0.19), false)
	_make_box("Power relay console", Vector3(0.95, 1.12, 0.18), Vector3(-8.5, 0.92, -9.3), dark, false)
	_make_emissive_box("Power relay warning", Vector3(0.66, 0.06, 0.03), Vector3(-8.5, 1.55, -9.18), amber, 2.0)

	_make_room_sign("SERVER VAULT  /  封存主機庫", Vector3(9.0, 3.0, -3.7), cyan)
	for rack_index in range(4):
		var rack_x := 7.5 + float(rack_index) * 1.75
		_make_box("Archive server rack", Vector3(0.78, 2.25, 0.78), Vector3(rack_x, 1.12, -8.3), dark, false)
		_make_emissive_box("Archive rack activity", Vector3(0.38, 0.055, 0.025), Vector3(rack_x, 1.72, -8.72), cyan if rack_index % 2 == 0 else violet, 1.7)
		_make_emissive_box("Archive rack lower status", Vector3(0.18, 0.035, 0.025), Vector3(rack_x, 0.72, -8.72), amber, 1.1)

	_make_room_sign("ARCHIVIST CHAMBER  /  檔案守衛核心室", Vector3(0.0, 3.35, -13.2), violet)
	_make_box("Archivist core dais", Vector3(4.8, 0.34, 3.5), Vector3(0.0, 0.18, -15.6), trim_color, false)
	_make_box("Archivist master console", Vector3(2.2, 1.45, 0.42), Vector3(0.0, 0.90, -17.2), dark, false)
	_make_emissive_box("Archivist master console face", Vector3(1.45, 0.72, 0.035), Vector3(0.0, 1.05, -17.44), violet, 1.9)
	_make_emissive_box("Black-site exit line", Vector3(7.0, 0.025, 0.18), Vector3(0.0, 0.02, -18.0), cyan, 1.6)
	for z_pos in [17.0, 10.0, 2.0, -6.0, -13.0]:
		_make_emissive_box("Black-site ceiling light", Vector3(1.8, 0.035, 0.44), Vector3(0.0, 4.08, z_pos), violet if int(z_pos) < 0 else cyan, 1.55)
		_add_point_light(Vector3(0.0, 3.42, z_pos), Color(0.44, 0.48, 0.88) if int(z_pos) < 0 else Color(0.22, 0.72, 0.96), 0.92, 8.0)
	for z_pos in [16.8, 8.0, -1.0, -10.5]:
		_add_caution_light(Vector3(-3.1, 2.35, z_pos), violet if int(z_pos) < 0 else cyan)
		_add_caution_light(Vector3(3.1, 2.35, z_pos), violet if int(z_pos) < 0 else amber)
	_make_room_sign("01 / IDENTITY", Vector3(-3.0, 2.55, 8.7), cyan)
	_make_room_sign("02 / SPECIMENS", Vector3(3.0, 2.55, 8.7), violet)
	_make_room_sign("03 / POWER", Vector3(-3.0, 2.55, -4.2), amber)
	_make_room_sign("04 / SERVER VAULT", Vector3(3.0, 2.55, -4.2), cyan)
	_make_room_sign("FINAL ARCHIVE  →", Vector3(0.0, 3.20, -17.8), violet)
	_add_ceiling_pipe_bundle(Vector3(0.0, 3.64, -0.75), 42.0, violet)
	_add_wall_monitor(Vector3(-14.45, 2.05, -4.2), cyan)
	_add_wall_monitor(Vector3(14.45, 2.05, 11.8), violet)

func _build_research_lab_layout() -> void:
	var floor_material := Color(0.105, 0.15, 0.17)
	var wall_material := Color(0.055, 0.095, 0.12)
	var trim_material := Color(0.16, 0.30, 0.34)
	var dark_material := Color(0.025, 0.045, 0.060)
	var cyan := Color(0.20, 0.85, 0.95)
	var amber := Color(0.98, 0.56, 0.22)
	_make_box("Underground lab floor", Vector3(31.0, 0.5, 46.0), Vector3(0.0, -0.25, -0.75), floor_material)
	_make_box("Lab west bulkhead", Vector3(0.55, 4.2, 46.0), Vector3(-15.5, 2.1, -0.75), wall_material)
	_make_box("Lab east bulkhead", Vector3(0.55, 4.2, 46.0), Vector3(15.5, 2.1, -0.75), wall_material)
	_make_box("Lab entrance bulkhead", Vector3(31.0, 4.2, 0.55), Vector3(0.0, 2.1, 22.25), wall_material)
	_make_box("Lab reactor bulkhead", Vector3(31.0, 4.2, 0.55), Vector3(0.0, 2.1, -23.75), wall_material)
	_make_box("Lab ceiling", Vector3(31.0, 0.30, 46.0), Vector3(0.0, 4.32, -0.75), Color(0.025, 0.045, 0.058), false)
	for side_x in [-3.4, 3.4]:
		_make_box("Lab partition north %s" % side_x, Vector3(0.38, 3.8, 10.6), Vector3(side_x, 1.9, 15.0), wall_material)
		_make_box("Lab partition middle %s" % side_x, Vector3(0.38, 3.8, 11.6), Vector3(side_x, 1.9, -0.2), wall_material)
		_make_box("Lab partition south %s" % side_x, Vector3(0.38, 3.8, 10.8), Vector3(side_x, 1.9, -15.2), wall_material)
		_make_box("Lab partition upper trim %s" % side_x, Vector3(0.46, 0.12, 32.0), Vector3(side_x, 3.76, -0.8), trim_material)
		_make_box("Lab wing divider %s" % side_x, Vector3(11.4, 3.5, 0.38), Vector3(side_x * 2.78, 1.75, 1.35), wall_material)
	_create_arch(-3.4, 7.5, trim_material)
	_create_arch(-3.4, -8.0, trim_material)
	_create_arch(3.4, -8.0, trim_material)
	records_gate = _create_gate("ResearchSecurityGate", Vector3(3.4, 1.55, 7.5), Vector3(0.34, 3.1, 3.55), Color(0.12, 0.42, 0.52))
	exit_gate = _create_gate("ResearchExitShutter", Vector3(0.0, 1.6, -19.0), Vector3(6.75, 3.2, 0.35), Color(0.12, 0.38, 0.46))
	_make_room_sign("SECURITY  /  保全控制室", Vector3(-9.0, 3.0, 11.7), cyan)
	_make_box("Security terminal A", Vector3(2.4, 1.1, 0.72), Vector3(-9.4, 0.72, 9.8), dark_material, false)
	_make_box("Security terminal screen", Vector3(1.25, 0.72, 0.08), Vector3(-9.4, 1.64, 9.38), Color(0.025, 0.22, 0.28), false)
	_make_emissive_box("Security terminal status", Vector3(0.68, 0.045, 0.025), Vector3(-9.4, 1.58, 9.32), cyan, 1.8)
	for rack_x in [-13.5, -12.1]:
		_make_box("Security data rack", Vector3(0.78, 2.3, 0.72), Vector3(rack_x, 1.15, 6.2), dark_material, false)
		_make_emissive_box("Data rack indicator", Vector3(0.055, 0.13, 0.035), Vector3(rack_x, 1.62, 5.82), cyan, 1.2)
	_make_room_sign("CRYO STORAGE  /  低溫樣本庫", Vector3(9.0, 3.0, 11.7), Color(0.62, 0.84, 1.0))
	for pod_index in range(3):
		var pod_x := 7.0 + float(pod_index) * 2.3
		_make_box("Cryo pod base %d" % pod_index, Vector3(1.5, 0.32, 2.2), Vector3(pod_x, 0.28, 8.4), trim_material, false)
		var pod := MeshInstance3D.new()
		pod.name = "Cryo specimen pod %d" % pod_index
		var pod_mesh := CylinderMesh.new()
		pod_mesh.top_radius = 0.48
		pod_mesh.bottom_radius = 0.48
		pod_mesh.height = 1.95
		pod.mesh = pod_mesh
		var pod_material := StandardMaterial3D.new()
		pod_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pod_material.albedo_color = Color(0.18, 0.66, 0.78, 0.40)
		pod_material.metallic = 0.25
		pod_material.roughness = 0.20
		pod.material_override = pod_material
		pod.position = Vector3(pod_x, 1.35, 8.4)
		add_child(pod)
		_make_emissive_box("Cryo pod light %d" % pod_index, Vector3(0.70, 0.06, 0.06), Vector3(pod_x, 2.42, 8.4), cyan, 1.4)
	_make_room_sign("REACTOR CONTROL  /  淨化控制室", Vector3(-9.0, 3.0, -3.7), amber)
	_make_box("Purge reactor console", Vector3(2.5, 1.35, 0.90), Vector3(-10.2, 0.68, -9.4), dark_material, false)
	_make_box("Purge reactor console screen", Vector3(1.15, 0.76, 0.08), Vector3(-10.2, 1.76, -9.88), Color(0.25, 0.09, 0.035), false)
	_make_emissive_box("Purge console warning", Vector3(0.72, 0.055, 0.028), Vector3(-10.2, 1.63, -9.82), amber, 1.8)
	_make_box("Coolant storage rack", Vector3(0.7, 2.1, 3.0), Vector3(-13.4, 1.05, -7.1), dark_material, false)
	_make_room_sign("SPECIMEN ARCHIVE  /  樣本檔案庫", Vector3(9.0, 3.0, -3.7), Color(0.80, 0.74, 0.96))
	for shelf_x in [8.0, 11.0, 13.5]:
		_make_box("Specimen archive shelf", Vector3(0.52, 2.1, 3.3), Vector3(shelf_x, 1.05, -8.0), dark_material, false)
		_make_emissive_box("Archive shelf strip", Vector3(0.045, 1.1, 0.035), Vector3(shelf_x - 0.28, 1.05, -8.0), Color(0.52, 0.60, 0.96), 1.1)
	_make_room_sign("CONTAINMENT CORE  /  收容核心", Vector3(0.0, 3.35, -13.2), Color(1.0, 0.40, 0.25))
	_make_box("Containment core platform", Vector3(4.2, 0.34, 3.2), Vector3(-1.9, 0.20, -15.8), trim_material, false)
	var core_ring := MeshInstance3D.new()
	core_ring.name = "Containment core ring"
	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 1.05
	core_mesh.bottom_radius = 1.05
	core_mesh.height = 2.6
	core_ring.mesh = core_mesh
	var core_material := StandardMaterial3D.new()
	core_material.albedo_color = Color(0.22, 0.42, 0.48, 0.48)
	core_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_material.emission_enabled = true
	core_material.emission = Color(0.12, 0.62, 0.78) * 0.45
	core_ring.material_override = core_material
	core_ring.position = Vector3(-1.9, 1.55, -15.8)
	add_child(core_ring)
	_make_emissive_box("Core warning strip", Vector3(4.0, 0.08, 0.08), Vector3(-1.9, 2.95, -17.3), amber, 1.5)
	for z_pos in [17.0, 11.0, 2.0, -5.0, -12.0, -17.0]:
		_make_box("Lab light housing", Vector3(2.05, 0.10, 0.72), Vector3(0.0, 3.98, z_pos), Color(0.018, 0.034, 0.045), false)
		_make_emissive_box("Lab light diffuser", Vector3(1.78, 0.035, 0.48), Vector3(0.0, 3.915, z_pos), Color(0.25, 0.72, 0.88), 1.6)
		_add_point_light(Vector3(0.0, 3.32, z_pos), Color(0.26, 0.70, 0.88), 0.9, 8.5)
	_make_room_sign("01 / SECURITY", Vector3(-3.0, 2.55, 8.7), cyan)
	_make_room_sign("02 / CRYO", Vector3(3.0, 2.55, 8.7), Color(0.62, 0.84, 1.0))
	_make_room_sign("03 / PURGE", Vector3(-3.0, 2.55, -4.2), amber)
	_make_room_sign("04 / ARCHIVE", Vector3(3.0, 2.55, -4.2), Color(0.80, 0.74, 0.96))
	_make_room_sign("EMERGENCY EXIT  →", Vector3(0.0, 3.20, -17.8), Color(0.36, 0.88, 0.90))
	_add_point_light(Vector3(-9.0, 3.3, 8.0), Color(0.22, 0.70, 0.88), 1.2, 7.0)
	_add_point_light(Vector3(9.0, 3.3, 8.0), Color(0.42, 0.72, 0.96), 1.0, 6.5)
	_add_point_light(Vector3(-9.0, 3.3, -8.0), Color(0.96, 0.42, 0.20), 1.0, 6.0)
	_add_point_light(Vector3(9.0, 3.3, -8.0), Color(0.52, 0.58, 0.96), 1.0, 6.5)
	_add_point_light(Vector3(0.0, 3.2, -16.0), Color(1.0, 0.22, 0.10), 1.3, 8.0)
	_decorate_research_lab_environment()


func _detail_root(object_name: String, position: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = object_name
	root.position = position
	root.visible = not _is_browser_runtime()
	root.add_to_group("environment_detail")
	add_child(root)
	return root

func _detail_box(parent: Node3D, object_name: String, size: Vector3, position: Vector3, color: Color, metallic: float = 0.12, emission_energy: float = 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = object_name
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.48
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission_energy
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance

func _detail_cylinder(parent: Node3D, object_name: String, radius: float, height: float, position: Vector3, color: Color, metallic: float = 0.35, transparent: bool = false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = object_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.30 if transparent else 0.52
	if transparent:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance

func _detail_sphere(parent: Node3D, object_name: String, radius: float, position: Vector3, color: Color, emission_energy: float = 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = object_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 8
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.18
	material.roughness = 0.34
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission_energy
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance

func _add_medical_cart(position: Vector3, _accent: Color) -> void:
	_spawn_environment_model(
		"res://assets/environment/medical-cart.glb",
		"DetailedMedicalCart",
		position,
		Vector3(0.0, 180.0, 0.0),
		Vector3.ONE
	)

func _add_iv_stand(position: Vector3, _accent: Color) -> void:
	_spawn_environment_model(
		"res://assets/environment/iv-stand.glb",
		"DetailedIVStand",
		position,
		Vector3.ZERO,
		Vector3.ONE
	)

func _add_medicine_cabinet(position: Vector3, rotation_degrees: Vector3 = Vector3.ZERO) -> void:
	_spawn_environment_model(
		"res://assets/environment/medicine-cabinet.glb",
		"MedicineCabinetModel",
		position,
		rotation_degrees,
		Vector3.ONE
	)

func _add_wall_monitor(position: Vector3, accent: Color) -> void:
	var monitor := _detail_root("Wall mounted medical monitor", position)
	_detail_box(monitor, "Monitor casing", Vector3(1.30, 0.86, 0.16), Vector3(0.0, 0.0, 0.0), Color(0.075, 0.10, 0.105), 0.40)
	_detail_box(monitor, "Monitor glass", Vector3(1.12, 0.65, 0.035), Vector3(0.0, 0.025, -0.10), Color(0.025, 0.12, 0.13), 0.10, 0.35)
	_detail_box(monitor, "Vitals waveform", Vector3(0.78, 0.035, 0.018), Vector3(-0.10, 0.12, -0.125), accent, 0.0, 2.0)
	_detail_box(monitor, "Vitals readout", Vector3(0.30, 0.16, 0.018), Vector3(0.32, -0.16, -0.125), Color(0.24, 0.48, 0.42), 0.0, 0.9)
	_detail_sphere(monitor, "Monitor status LED", 0.035, Vector3(0.54, -0.31, -0.12), accent, 2.0)

func _add_sample_tank(position: Vector3, accent: Color) -> void:
	var tank := _detail_root("Additional specimen containment tank", position)
	_detail_cylinder(tank, "Tank base", 0.56, 0.20, Vector3(0.0, 0.10, 0.0), Color(0.12, 0.20, 0.23))
	_detail_cylinder(tank, "Tank glass", 0.39, 1.65, Vector3(0.0, 1.02, 0.0), Color(0.24, 0.62, 0.72, 0.30), 0.25, true)
	_detail_cylinder(tank, "Tank fluid", 0.30, 0.78, Vector3(0.0, 0.56, 0.0), Color(accent.r, accent.g, accent.b, 0.28), 0.10, true)
	_detail_cylinder(tank, "Tank cap", 0.48, 0.12, Vector3(0.0, 1.90, 0.0), Color(0.34, 0.43, 0.46))
	_detail_box(tank, "Tank status strip", Vector3(0.08, 0.54, 0.06), Vector3(0.42, 1.02, 0.0), accent, 0.0, 1.8)
	_detail_sphere(tank, "Tank indicator", 0.07, Vector3(0.0, 2.05, 0.0), accent, 2.0)

func _add_ceiling_pipe_bundle(center: Vector3, length: float, accent: Color) -> void:
	var bundle := _detail_root("Overhead service pipe bundle", center)
	for index in range(3):
		var pipe := _detail_cylinder(bundle, "Overhead conduit", 0.055 if index == 0 else 0.038, length, Vector3((float(index) - 1.0) * 0.34, 0.0, 0.0), Color(0.25, 0.31, 0.31) if index != 1 else accent)
		pipe.rotation.x = PI * 0.5

func _add_caution_light(position: Vector3, accent: Color) -> void:
	var lamp := _detail_root("Emergency warning beacon", position)
	_detail_box(lamp, "Beacon mount", Vector3(0.42, 0.16, 0.30), Vector3(0.0, -0.12, 0.0), Color(0.09, 0.12, 0.12), 0.45)
	_detail_sphere(lamp, "Beacon lens", 0.17, Vector3(0.0, 0.05, 0.0), accent, 2.5)

func _decorate_hospital_environment() -> void:
	# The central hallway now has overhead services, recessed wall panels and
	# believable emergency hardware rather than large empty wall surfaces.
	_add_ceiling_pipe_bundle(Vector3(0.0, 3.66, -0.75), 42.0, Color(0.56, 0.62, 0.52))
	_add_caution_light(Vector3(-3.12, 2.35, 17.0), Color(0.88, 0.18, 0.12))
	_add_caution_light(Vector3(3.12, 2.35, -10.5), Color(0.92, 0.42, 0.12))
	for z_pos in [13.5, 2.5, -4.5, -11.5]:
		_detail_box(_detail_root("Corridor utility wall panel", Vector3(-3.10, 1.85, z_pos)), "Panel body", Vector3(0.10, 0.88, 1.12), Vector3.ZERO, Color(0.15, 0.21, 0.20), 0.35)
		_detail_box(_detail_root("Corridor utility wall panel", Vector3(3.10, 1.85, z_pos)), "Panel body", Vector3(0.10, 0.88, 1.12), Vector3.ZERO, Color(0.15, 0.21, 0.20), 0.35)
	# Triage: equipment carts, infusion stands, wall diagnostics and bedside details.
	_add_medical_cart(Vector3(-13.25, 0.0, 14.0), Color(0.24, 0.48, 0.38))
	_add_iv_stand(Vector3(-5.20, 0.0, 11.8), Color(0.30, 0.75, 0.62))
	_add_wall_monitor(Vector3(-13.95, 2.08, 10.8), Color(0.30, 0.92, 0.72))
	_detail_box(_detail_root("Triage supply cabinet detail", Vector3(-14.2, 0.0, 6.2)), "Cabinet upper door", Vector3(0.08, 0.62, 0.38), Vector3(0.48, 1.25, 0.0), Color(0.28, 0.35, 0.31))
	# Records: stacked patient files, a second terminal and rolling archive bins.
	_add_medical_cart(Vector3(13.75, 0.0, 15.2), Color(0.64, 0.49, 0.22))
	_add_medicine_cabinet(Vector3(11.9, 0.0, 14.6), Vector3(0.0, 180.0, 0.0))
	_add_wall_monitor(Vector3(14.75, 2.00, 9.9), Color(0.88, 0.76, 0.38))
	for index in range(4):
		var file_stack := _detail_root("Records archive file stack", Vector3(7.1 + float(index % 2) * 0.42, 0.0, 13.2 + float(index / 2) * 0.42))
		for level in range(3):
			_detail_box(file_stack, "Patient file archive box", Vector3(0.34, 0.20, 0.30), Vector3(0.0, 0.18 + float(level) * 0.20, 0.0), [Color(0.48, 0.34, 0.22), Color(0.35, 0.43, 0.36), Color(0.55, 0.48, 0.29)][posmod(index + level, 3)])
	# Generator room: heavy power cabinets, coolant conduits and service cases.
	_add_medical_cart(Vector3(-13.2, 0.0, -12.0), Color(0.62, 0.34, 0.18))
	_add_wall_monitor(Vector3(-5.2, 2.0, -10.6), Color(1.0, 0.48, 0.20))
	for index in range(3):
		_detail_box(_detail_root("Generator auxiliary cabinet", Vector3(-14.5 + float(index) * 0.9, 0.0, -4.8)), "Power cabinet", Vector3(0.62, 1.78, 0.58), Vector3.ZERO, Color(0.13, 0.19, 0.18), 0.55)
		_detail_box(_detail_root("Generator auxiliary cabinet", Vector3(-14.5 + float(index) * 0.9, 0.0, -4.8)), "Cabinet status", Vector3(0.30, 0.045, 0.025), Vector3(0.0, 0.45, -0.30), Color(0.96, 0.48, 0.16), 0.0, 1.6)
	# Supply wing and isolation ward gain stacked cases, privacy screens and clinical equipment.
	_add_medical_cart(Vector3(13.1, 0.0, -12.5), Color(0.38, 0.48, 0.28))
	for index in range(3):
		_detail_box(_detail_root("Warehouse supply case", Vector3(5.6 + float(index % 2) * 1.0, 0.0, -13.0 + float(index) * 0.65)), "Supply crate", Vector3(0.86, 0.56, 0.72), Vector3.ZERO, Color(0.24, 0.30, 0.22))
	_add_iv_stand(Vector3(-5.0, 0.0, -15.5), Color(0.62, 0.78, 0.66))
	_add_wall_monitor(Vector3(2.65, 2.0, -13.0), Color(0.92, 0.30, 0.22))
	_add_caution_light(Vector3(2.7, 2.4, -18.3), Color(0.96, 0.18, 0.12))

func _decorate_research_lab_environment() -> void:
	# Industrial overhead cooling loops and high-voltage cable trays.
	_add_ceiling_pipe_bundle(Vector3(0.0, 3.64, -0.75), 42.0, Color(0.18, 0.62, 0.72))
	_add_caution_light(Vector3(-3.1, 2.35, 16.8), Color(0.15, 0.78, 0.92))
	_add_caution_light(Vector3(3.1, 2.35, -10.5), Color(0.98, 0.38, 0.12))
	_spawn_environment_model(
		"res://assets/environment/sf-wall-panel-equipment-kit.glb",
		"SFWallPanelEquipmentKitLeft",
		Vector3(-3.05, 1.82, -0.5),
		Vector3(0.0, 90.0, 0.0),
		Vector3.ONE
	)
	_spawn_environment_model(
		"res://assets/environment/sf-wall-panel-equipment-kit.glb",
		"SFWallPanelEquipmentKitRight",
		Vector3(3.05, 1.82, -0.5),
		Vector3(0.0, -90.0, 0.0),
		Vector3.ONE
	)
	# Security control room: staffed terminals and diagnostic displays.
	_add_wall_monitor(Vector3(-14.45, 2.08, 12.3), Color(0.14, 0.88, 1.0))
	_add_medical_cart(Vector3(-5.3, 0.0, 14.7), Color(0.12, 0.50, 0.68))
	for index in range(3):
		_detail_box(_detail_root("Security data cartridge rack", Vector3(-13.8 + float(index) * 0.8, 0.0, 5.6)), "Data cartridge module", Vector3(0.55, 1.55, 0.56), Vector3.ZERO, Color(0.09, 0.18, 0.22), 0.62)
		_detail_box(_detail_root("Security data cartridge rack", Vector3(-13.8 + float(index) * 0.8, 0.0, 5.6)), "Cartridge status light", Vector3(0.28, 0.035, 0.025), Vector3(0.0, 0.38, -0.29), Color(0.10, 0.82, 0.98), 0.0, 1.8)
	# Cryo storage: more specimen vessels, a sample trolley and chilled pipework.
	_add_sample_tank(Vector3(13.7, 0.0, 14.2), Color(0.22, 0.82, 1.0))
	_add_sample_tank(Vector3(6.2, 0.0, 14.1), Color(0.16, 0.66, 0.92))
	_add_medical_cart(Vector3(13.4, 0.0, 5.6), Color(0.20, 0.62, 0.82))
	# Reactor control: power converters, coolant tanks and exposed pipe connections.
	_add_wall_monitor(Vector3(-14.5, 2.05, -5.0), Color(1.0, 0.45, 0.16))
	for index in range(3):
		_detail_box(_detail_root("Reactor power converter", Vector3(-13.8 + float(index) * 1.05, 0.0, -13.0)), "Converter housing", Vector3(0.78, 1.55, 0.72), Vector3.ZERO, Color(0.10, 0.17, 0.19), 0.65)
		_detail_box(_detail_root("Reactor power converter", Vector3(-13.8 + float(index) * 1.05, 0.0, -13.0)), "Converter warning display", Vector3(0.34, 0.06, 0.03), Vector3(0.0, 0.42, -0.38), Color(0.98, 0.34, 0.12), 0.0, 1.8)
	# Archive and containment: specimen trays, sealed drums and a second diagnostic station.
	_add_medical_cart(Vector3(13.4, 0.0, -13.0), Color(0.43, 0.35, 0.68))
	_add_sample_tank(Vector3(5.9, 0.0, -13.0), Color(0.62, 0.40, 0.95))
	_add_wall_monitor(Vector3(14.5, 2.08, -5.2), Color(0.64, 0.58, 1.0))
	for index in range(3):
		_detail_cylinder(_detail_root("Containment coolant drum", Vector3(4.8 + float(index) * 1.0, 0.0, -17.7)), "Coolant storage drum", 0.34, 0.90, Vector3.ZERO, Color(0.10, 0.25, 0.31), 0.55)
		_detail_box(_detail_root("Containment coolant drum", Vector3(4.8 + float(index) * 1.0, 0.0, -17.7)), "Drum warning band", Vector3(0.68, 0.10, 0.68), Vector3(0.0, 0.22, 0.0), Color(0.96, 0.45, 0.12), 0.0, 0.4)

func _create_arch(x: float, z: float, color: Color) -> void:
	_make_box("Door frame post", Vector3(0.46, 3.45, 0.34), Vector3(x, 1.72, z - 1.82), color, false)
	_make_box("Door frame post", Vector3(0.46, 3.45, 0.34), Vector3(x, 1.72, z + 1.82), color, false)
	_make_box("Door frame header", Vector3(0.46, 0.34, 3.95), Vector3(x, 3.38, z), color, false)

func _make_browser_environment_placeholder(instance_name: String, position: Vector3, rotation_degrees: Vector3 = Vector3.ZERO, scale_value: Vector3 = Vector3.ONE) -> Node3D:
	# The detailed imported GLBs are useful on desktop but unnecessarily expensive
	# for WebGL. Use small primitive proxies instead; beds use _add_bed's own proxy.
	if instance_name == "AbandonedHospitalGurney":
		return null
	var proxy := Node3D.new()
	proxy.name = instance_name
	proxy.position = position
	proxy.rotation_degrees = rotation_degrees
	proxy.scale = scale_value
	proxy.visible = false
	proxy.add_to_group("environment_asset")
	proxy.add_to_group("environment_detail")
	match instance_name:
		"MedicineCabinetModel":
			_detail_box(proxy, "Cabinet body", Vector3(0.92, 1.85, 0.52), Vector3(0.0, 0.93, 0.0), Color(0.18, 0.24, 0.22), 0.24)
			_detail_box(proxy, "Cabinet door", Vector3(0.82, 1.70, 0.035), Vector3(0.0, 0.93, -0.28), Color(0.29, 0.36, 0.31), 0.18)
			_detail_box(proxy, "Cabinet handle", Vector3(0.035, 0.45, 0.045), Vector3(0.31, 0.93, -0.32), Color(0.66, 0.69, 0.57), 0.55)
		"DetailedMedicalCart":
			_detail_box(proxy, "Cart upper tray", Vector3(0.90, 0.075, 0.56), Vector3(0.0, 0.90, 0.0), Color(0.55, 0.61, 0.56), 0.28)
			_detail_box(proxy, "Cart lower tray", Vector3(0.82, 0.07, 0.50), Vector3(0.0, 0.28, 0.0), Color(0.34, 0.42, 0.39), 0.30)
			_detail_box(proxy, "Cart handle", Vector3(0.08, 0.62, 0.08), Vector3(0.37, 1.18, 0.18), Color(0.66, 0.70, 0.63), 0.55)
			for wheel_x in [-0.34, 0.34]:
				for wheel_z in [-0.20, 0.20]:
					_detail_box(proxy, "Cart caster", Vector3(0.13, 0.15, 0.13), Vector3(wheel_x, 0.09, wheel_z), Color(0.08, 0.10, 0.10), 0.12)
		"DetailedIVStand":
			_detail_cylinder(proxy, "IV stand pole", 0.035, 1.85, Vector3(0.0, 1.0, 0.0), Color(0.66, 0.72, 0.68), 0.62)
			_detail_box(proxy, "IV stand base", Vector3(0.62, 0.08, 0.62), Vector3(0.0, 0.08, 0.0), Color(0.43, 0.49, 0.46), 0.45)
			_detail_box(proxy, "IV stand hook", Vector3(0.42, 0.035, 0.035), Vector3(0.0, 1.91, 0.0), Color(0.68, 0.74, 0.69), 0.50)
			_detail_box(proxy, "IV fluid bag", Vector3(0.24, 0.34, 0.12), Vector3(0.18, 1.53, 0.0), Color(0.56, 0.78, 0.70), 0.06)
		"SFWallPanelEquipmentKitLeft", "SFWallPanelEquipmentKitRight":
			_detail_box(proxy, "Wall equipment housing", Vector3(1.10, 1.35, 0.25), Vector3(0.0, 0.0, 0.0), Color(0.16, 0.24, 0.27), 0.46)
			_detail_box(proxy, "Wall equipment screen", Vector3(0.72, 0.48, 0.035), Vector3(0.0, 0.18, -0.15), Color(0.045, 0.19, 0.23), 0.10, 0.55)
			_detail_box(proxy, "Wall equipment status", Vector3(0.58, 0.045, 0.025), Vector3(0.0, -0.34, -0.15), Color(0.18, 0.82, 0.85), 0.0, 1.1)
		_:
			_detail_box(proxy, "Environment prop", Vector3(0.72, 0.82, 0.48), Vector3(0.0, 0.41, 0.0), Color(0.25, 0.32, 0.30), 0.22)
	add_child(proxy)
	return proxy


func _spawn_environment_model(asset_path: String, instance_name: String, position: Vector3, rotation_degrees: Vector3 = Vector3.ZERO, scale_value: Vector3 = Vector3.ONE) -> Node3D:
	# Keep selected high-impact furniture as real imported GLBs in the browser.
	# Other props retain lightweight proxies to protect mobile/WebGL frame time.
	if _is_browser_runtime() and not BROWSER_IMPORTED_ENVIRONMENT_MODELS.has(instance_name):
		return _make_browser_environment_placeholder(instance_name, position, rotation_degrees, scale_value)
	var packed_scene := load(asset_path) as PackedScene
	if packed_scene == null:
		push_error("ENVIRONMENT_MODEL_LOAD_FAILED: %s" % asset_path)
		if _is_browser_runtime():
			return _make_browser_environment_placeholder(instance_name, position, rotation_degrees, scale_value)
		return null
	var instance := packed_scene.instantiate() as Node3D
	if instance == null:
		push_error("ENVIRONMENT_MODEL_ROOT_INVALID: %s" % asset_path)
		return null
	instance.name = instance_name
	instance.position = position
	instance.rotation_degrees = rotation_degrees
	instance.scale = scale_value
	instance.visible = true
	instance.add_to_group("environment_asset")
	instance.add_to_group("environment_detail")
	add_child(instance)
	return instance

func _add_bed(center: Vector3, fabric_color: Color) -> void:
	# The worn gurney is a textured, multi-mesh CC0 GLB rather than a collection of boxes.
	var gurney := _spawn_environment_model(
		"res://assets/environment/hospital-gurney.glb",
		"AbandonedHospitalGurney",
		center,
		Vector3(0.0, 90.0, 0.0),
		Vector3(1.25, 1.0, 1.8)
	)
	if gurney == null:
		if _is_browser_runtime():
			var browser_bed := Node3D.new()
			browser_bed.name = "BrowserLowPolyHospitalBed"
			browser_bed.position = center
			browser_bed.visible = false
			browser_bed.add_to_group("environment_detail")
			add_child(browser_bed)
			_detail_box(browser_bed, "Bed frame", Vector3(1.55, 0.30, 2.6), Vector3(0.0, 0.43, 0.0), Color(0.23, 0.27, 0.26), 0.24)
			_detail_box(browser_bed, "Hospital mattress", Vector3(1.48, 0.24, 2.5), Vector3(0.0, 0.68, 0.0), fabric_color, 0.04)
			_detail_box(browser_bed, "Hospital pillow", Vector3(1.05, 0.15, 0.48), Vector3(0.0, 0.86, -0.83), Color(0.69, 0.72, 0.65), 0.02)
			_detail_box(browser_bed, "Bed footboard", Vector3(1.58, 0.70, 0.12), Vector3(0.0, 0.77, 1.28), Color(0.31, 0.35, 0.32), 0.22)
			return
		# Keep a safe fallback if the model host is temporarily unavailable during a development build.
		_make_box("Bed frame", Vector3(1.55, 0.30, 2.6), center + Vector3(0.0, 0.43, 0.0), Color(0.23, 0.27, 0.26), false)
		_make_box("Hospital mattress", Vector3(1.48, 0.24, 2.5), center + Vector3(0.0, 0.68, 0.0), fabric_color, false)
		_make_box("Hospital pillow", Vector3(1.05, 0.15, 0.48), center + Vector3(0.0, 0.86, -0.83), Color(0.69, 0.72, 0.65), false)
		_make_box("Bed footboard", Vector3(1.58, 0.70, 0.12), center + Vector3(0.0, 0.77, 1.28), Color(0.31, 0.35, 0.32), false)

func _add_desk(center: Vector3, wood_color: Color) -> void:
	_make_box("Desk top", Vector3(2.1, 0.14, 0.88), center + Vector3(0.0, 1.05, 0.0), wood_color, false)
	for x_offset in [-0.86, 0.86]:
		for z_offset in [-0.30, 0.30]:
			_make_box("Desk leg", Vector3(0.12, 1.0, 0.12), center + Vector3(x_offset, 0.5, z_offset), Color(0.12, 0.15, 0.14), false)
	_make_box("Desk monitor", Vector3(0.72, 0.48, 0.10), center + Vector3(0.0, 1.38, -0.22), Color(0.045, 0.12, 0.12), false)
	_make_box("Monitor screen", Vector3(0.60, 0.34, 0.025), center + Vector3(0.0, 1.39, -0.16), Color(0.10, 0.30, 0.25), false)
	_make_box("Monitor stand", Vector3(0.12, 0.20, 0.12), center + Vector3(0.0, 1.20, -0.22), Color(0.16, 0.20, 0.19), false)
	_make_box("Desk keyboard", Vector3(0.62, 0.035, 0.22), center + Vector3(0.0, 1.145, 0.20), Color(0.075, 0.09, 0.085), false)
	_make_box("Desk drawer unit", Vector3(0.44, 0.52, 0.62), center + Vector3(-0.66, 0.72, 0.02), Color(0.16, 0.19, 0.18), false)
	_make_box("Desk drawer handle", Vector3(0.20, 0.035, 0.025), center + Vector3(-0.66, 0.78, -0.30), Color(0.58, 0.62, 0.54), false)
	_make_box("Desk paperwork", Vector3(0.42, 0.025, 0.30), center + Vector3(0.61, 1.145, 0.18), Color(0.68, 0.68, 0.56), false)
	_make_box("Desk chair seat", Vector3(0.72, 0.14, 0.68), center + Vector3(0.0, 0.55, 1.12), Color(0.13, 0.18, 0.17), false)
	_make_box("Desk chair back", Vector3(0.72, 0.72, 0.13), center + Vector3(0.0, 0.96, 1.42), Color(0.16, 0.22, 0.20), false)

func _make_room_sign(text_value: String, position: Vector3, color: Color) -> void:
	var sign := Label3D.new()
	sign.text = text_value
	sign.position = position
	sign.font_size = 40
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = color
	sign.outline_size = 7
	sign.pixel_size = 0.004
	add_child(sign)

func _add_point_light(position: Vector3, color: Color, energy: float, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.position = position
	light.visible = not _is_browser_runtime()
	light.add_to_group("emergency_lights")
	light.light_color = color
	light.light_energy = energy * 1.24
	light.omni_range = light_range
	light.omni_attenuation = 1.45
	add_child(light)

func _make_emissive_box(object_name: String, size: Vector3, position: Vector3, color: Color, energy: float = 1.5) -> MeshInstance3D:
	var panel := MeshInstance3D.new()
	panel.name = object_name
	var mesh := BoxMesh.new()
	mesh.size = size
	panel.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.roughness = 0.36
	panel.material_override = material
	panel.position = position
	add_child(panel)
	return panel


func _get_architecture_material(material_kind: String) -> StandardMaterial3D:
	if architecture_material_cache.has(material_kind):
		return architecture_material_cache[material_kind] as StandardMaterial3D

	var texture_stem := ""
	var tint := Color.WHITE
	var uv_scale := Vector3.ONE
	var roughness_value := 0.82
	var metallic_value := 0.04
	match material_kind:
		"hospital_floor":
			texture_stem = "floor_tiles"
			tint = Color(0.78, 0.83, 0.77)
			uv_scale = Vector3(13.0, 1.0, 20.0)
			roughness_value = 0.92
		"laboratory_floor":
			texture_stem = "floor_tiles"
			tint = Color(0.56, 0.72, 0.82)
			uv_scale = Vector3(13.0, 1.0, 20.0)
			roughness_value = 0.80
		"hospital_wall":
			texture_stem = "hospital_wall"
			tint = Color(0.78, 0.85, 0.77)
			uv_scale = Vector3(5.0, 2.2, 1.0)
			roughness_value = 0.92
		"laboratory_wall":
			texture_stem = "laboratory_wall"
			tint = Color(0.58, 0.76, 0.88)
			uv_scale = Vector3(5.0, 2.2, 1.0)
			roughness_value = 0.72
		"ceiling":
			texture_stem = "ceiling_metal"
			tint = Color(0.70, 0.78, 0.78)
			uv_scale = Vector3(12.0, 1.0, 18.0)
			roughness_value = 0.58
			metallic_value = 0.30
		_:
			return null

	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.albedo_texture = load("res://assets/architecture/%s_color.jpg" % texture_stem) as Texture2D
	material.normal_enabled = true
	material.normal_texture = load("res://assets/architecture/%s_normal.jpg" % texture_stem) as Texture2D
	material.roughness = roughness_value
	material.roughness_texture = load("res://assets/architecture/%s_roughness.jpg" % texture_stem) as Texture2D
	material.metallic = metallic_value
	material.uv1_scale = uv_scale
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _is_browser_runtime() else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if material.albedo_texture == null or material.normal_texture == null or material.roughness_texture == null:
		push_error("ARCHITECTURE_TEXTURE_MISSING: %s" % material_kind)
	architecture_material_cache[material_kind] = material
	return material

func _get_box_material_kind(object_name: String) -> String:
	var lower_name := object_name.to_lower()
	if chapter_id == 4:
		return ""
	var use_laboratory_palette := chapter_id == 2 or chapter_id == 3
	if lower_name.contains("floor") or lower_name.contains("expansion joint") or lower_name.contains("floor guide"):
		return "laboratory_floor" if use_laboratory_palette else "hospital_floor"
	if lower_name.contains("ceiling") or lower_name.contains("service spine") or lower_name.contains("light housing"):
		return "ceiling"
	if lower_name.contains("wall") or lower_name.contains("bulkhead") or lower_name.contains("partition"):
		return "laboratory_wall" if use_laboratory_palette else "hospital_wall"
	return ""
func _make_box(object_name: String, size: Vector3, position: Vector3, color: Color, solid: bool = true) -> Node3D:
	var holder: Node3D = StaticBody3D.new() if solid else Node3D.new()
	holder.name = object_name
	holder.position = position
	add_child(holder)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material_kind := _get_box_material_kind(object_name)
	var material: StandardMaterial3D
	if not material_kind.is_empty():
		material = _get_architecture_material(material_kind)
	else:
		material = StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.78
		material.metallic = 0.045
	mesh_instance.material_override = material
	holder.add_child(mesh_instance)
	if solid:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		holder.add_child(collision)
	return holder

func _create_gate(object_name: String, position: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var gate := StaticBody3D.new()
	gate.name = object_name
	gate.position = position
	add_child(gate)
	var mesh := MeshInstance3D.new()
	mesh.name = "GateMesh"
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.46
	material.roughness = 0.46
	mesh.material_override = material
	gate.add_child(mesh)
	var collision := CollisionShape3D.new()
	collision.name = "GateCollision"
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	gate.add_child(collision)
	return gate

func _open_gate(gate: StaticBody3D, lift_height: float) -> void:
	if not is_instance_valid(gate) or bool(gate.get_meta("opened", false)):
		return
	gate.set_meta("opened", true)
	var collision := gate.get_node_or_null("GateCollision") as CollisionShape3D
	var mesh := gate.get_node_or_null("GateMesh") as MeshInstance3D
	if is_instance_valid(collision):
		collision.set_deferred("disabled", true)
	if is_instance_valid(mesh):
		var tween := create_tween()
		tween.tween_property(mesh, "position:y", lift_height, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _update_cinematic_camera(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(camera):
		return
	# Motion-comfort camera: no spring lag, bob, roll or FOV pulse.
	# A farther shoulder anchor reduces screen-space parallax while moving.
	var camera_delta := clampf(delta, 0.0, 0.05)
	var player_crouched := bool(player.get("is_crouching"))
	var stance_camera_drop := 0.24 if player_crouched else 0.0
	var camera_offset_local := Vector3(COMFORT_CAMERA_OFFSET.x, COMFORT_CAMERA_OFFSET.y - stance_camera_drop, camera_comfort_distance)
	var camera_offset := camera_offset_local.rotated(Vector3.RIGHT, camera_pitch).rotated(Vector3.UP, camera_yaw)
	camera.global_position = player.global_position + camera_offset

	var camera_forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
	var look_height := COMFORT_CAMERA_LOOK_HEIGHT - stance_camera_drop * 0.78
	var camera_look_target := player.global_position + Vector3(0.10, look_height, 0.0) + camera_forward * COMFORT_CAMERA_LOOK_DISTANCE
	if autopilot_enabled and autopilot_camera_aim_active:
		camera_look_target = autopilot_camera_aim_point
	var desired_forward := camera_look_target - camera.global_position
	if desired_forward.length_squared() < 0.0001:
		return
	desired_forward = desired_forward.normalized()

	# Manual aiming follows user input immediately; only AUTO target lock eases.
	if autopilot_enabled and autopilot_camera_aim_active:
		var current_forward := -camera.global_basis.z.normalized()
		var look_response := lerpf(22.0, 2.7, camera_auto_turn_smoothness)
		var look_blend := 1.0 - exp(-look_response * camera_delta)
		desired_forward = current_forward.slerp(desired_forward, look_blend).normalized()
	camera.look_at(camera.global_position + desired_forward * 24.0, Vector3.UP)


func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PLAYER_SCRIPT)
	player.position = Vector3(0.0, 0.05, 14.6)
	player.set("game_manager", self)
	add_child(player)

func _spawn_camera() -> void:
	camera = Camera3D.new()
	camera.name = "FollowCamera"
	camera.current = true
	camera.fov = COMFORT_CAMERA_FOV
	camera.near = 0.08
	add_child(camera)
	camera.global_position = player.global_position + Vector3(COMFORT_CAMERA_OFFSET.x, COMFORT_CAMERA_OFFSET.y, camera_comfort_distance)
	camera.look_at(player.global_position + Vector3(0.10, COMFORT_CAMERA_LOOK_HEIGHT, -COMFORT_CAMERA_LOOK_DISTANCE), Vector3.UP)

func _spawn_infected() -> void:
	if investigation_mode:
		remaining_infected = 0
		chapter_boss = null
		chapter_boss_active = false
		return
	var enemy_specs: Array[Dictionary]
	match chapter_id:
		1:
			enemy_specs = [
				{"name": "TriageShambler", "position": Vector3(-9.2, 0.05, 8.8), "variant": "shambler"},
				{"name": "RecordsRunner", "position": Vector3(9.5, 0.05, 9.0), "variant": "runner"},
				{"name": "SupplyWalker", "position": Vector3(9.3, 0.05, -8.0), "variant": "shambler"},
				{"name": "GeneratorBrute", "position": Vector3(-9.0, 0.05, -8.7), "variant": "brute"},
				{"name": "IsolationPatient", "position": Vector3(-1.8, 0.05, -15.3), "variant": "runner"},
				{"name": "WardBrute", "position": Vector3(1.7, 0.05, -16.5), "variant": "brute", "elite": true, "boss": true}
			]
		2:
			enemy_specs = [
				{"name": "LabSpecimenA", "position": Vector3(-9.2, 0.05, 8.8), "variant": "shambler"},
				{"name": "CryoRunner", "position": Vector3(9.5, 0.05, 9.0), "variant": "runner"},
				{"name": "ArchiveSpecimen", "position": Vector3(9.3, 0.05, -8.0), "variant": "shambler"},
				{"name": "PurgeBrute", "position": Vector3(-9.0, 0.05, -8.7), "variant": "brute"},
				{"name": "CoreRunner", "position": Vector3(-1.8, 0.05, -15.3), "variant": "runner"},
				{"name": "PrototypeOmega", "position": Vector3(1.7, 0.05, -16.5), "variant": "brute", "elite": true, "boss": true, "boss_archetype": "omega"}
			]
		3:
			enemy_specs = [
				{"name": "PlatformDrifter", "position": Vector3(-9.2, 0.05, 8.8), "variant": "shambler"},
				{"name": "TicketRunner", "position": Vector3(9.5, 0.05, 9.0), "variant": "runner"},
				{"name": "MaintenanceWalker", "position": Vector3(9.3, 0.05, -8.0), "variant": "shambler"},
				{"name": "SignalBrute", "position": Vector3(-9.0, 0.05, -8.7), "variant": "brute"},
				{"name": "TunnelRunner", "position": Vector3(-1.8, 0.05, -15.3), "variant": "runner"},
				{"name": "TrackCrawler", "position": Vector3(1.7, 0.05, -16.5), "variant": "shambler"},
				{"name": "TransitOverseer", "position": Vector3(0.0, 0.05, -12.8), "variant": "brute", "elite": true, "boss": true}
			]
		5:
			enemy_specs = [
				{"name": "IdentityGuard", "position": Vector3(-9.2, 0.05, 8.8), "variant": "shambler"},
				{"name": "SpecimenRunner", "position": Vector3(9.5, 0.05, 9.0), "variant": "runner"},
				{"name": "ServerSentinelA", "position": Vector3(9.3, 0.05, -8.0), "variant": "brute"},
				{"name": "ServerSentinelB", "position": Vector3(-9.0, 0.05, -8.7), "variant": "shambler"},
				{"name": "ArchiveRunnerA", "position": Vector3(-1.8, 0.05, -15.3), "variant": "runner"},
				{"name": "ArchiveRunnerB", "position": Vector3(1.7, 0.05, -16.5), "variant": "runner"},
				{"name": "ArchivistSentinel", "position": Vector3(0.0, 0.05, -12.8), "variant": "brute", "elite": true, "boss": true, "boss_archetype": "omega"}
			]
		_:
			enemy_specs = [
				{"name": "CommandShambler", "position": Vector3(-9.2, 0.05, 8.8), "variant": "shambler"},
				{"name": "FuelRunner", "position": Vector3(9.5, 0.05, 9.0), "variant": "runner"},
				{"name": "SupplyWalker", "position": Vector3(9.3, 0.05, -8.0), "variant": "shambler"},
				{"name": "EvacBrute", "position": Vector3(-9.0, 0.05, -8.7), "variant": "brute"},
				{"name": "CheckpointRunnerA", "position": Vector3(-1.8, 0.05, -15.3), "variant": "runner"},
				{"name": "CheckpointRunnerB", "position": Vector3(1.7, 0.05, -16.5), "variant": "runner"},
				{"name": "SurfaceBrute", "position": Vector3(-5.0, 0.05, -13.0), "variant": "brute"},
				{"name": "SurfaceOmegaPrime", "position": Vector3(5.0, 0.05, -13.0), "variant": "brute", "elite": true, "boss": true, "boss_archetype": "omega"}
			]
	remaining_infected = enemy_specs.size()
	for spec in enemy_specs:
		var infected := CharacterBody3D.new()
		infected.name = String(spec["name"])
		infected.set_script(ENEMY_SCRIPT)
		infected.set("variant", String(spec["variant"]))
		infected.set("difficulty_id", difficulty_id)
		infected.set("is_elite_commander", bool(spec.get("elite", false)))
		infected.set("is_boss", bool(spec.get("boss", false)))
		infected.set("boss_archetype", String(spec.get("boss_archetype", "ward")))
		infected.set("player", player)
		infected.set("game_manager", self)
		infected.position = spec["position"]
		add_child(infected)
		if bool(spec.get("boss", false)):
			chapter_boss = infected
func _spawn_pickups() -> void:
	if investigation_mode:
		return
	_create_pickup("TriageMedicalKit", "medkit", 35, Vector3(-11.4, 0.0, 6.0))
	_create_pickup("StorageShellCache", "ammo", 24, Vector3(11.3, 0.0, -6.8))
	_create_pickup("StoragePistolAmmo", "pistol_ammo", 24, Vector3(12.8, 0.0, -10.2))
	if chapter_id == 2:
		chapter_pulse_rifle_pickup = _create_special_equipment_prop("ResearchPulseRifle", "pulse_rifle", "領取電磁步槍", Vector3(-13.4, 0.05, 5.1))
		chapter_acid_guard_pickup = _create_special_equipment_prop("CryoAcidGuard", "acid_suit", "裝備防腐蝕模組", Vector3(13.5, 0.05, 5.1))
	elif chapter_id == 3:
		_create_pickup("PlatformMedicalCache", "medkit", 30, Vector3(12.0, 0.0, 13.0))
		_create_pickup("SignalShellCache", "ammo", 28, Vector3(-12.0, 0.0, -12.0))
		chapter_pulse_rifle_pickup = _create_special_equipment_prop("TransitPulseRifle", "pulse_rifle", "領取電磁步槍", Vector3(-13.4, 0.05, 5.1))
	elif chapter_id == 4:
		_create_pickup("CommandMedicalCache", "medkit", 35, Vector3(-12.0, 0.0, 13.0))
		_create_pickup("FieldAmmoCache", "ammo", 32, Vector3(12.0, 0.0, -12.0))
		chapter_pulse_rifle_pickup = _create_special_equipment_prop("SurfacePulseRifle", "pulse_rifle", "領取電磁步槍", Vector3(-13.4, 0.05, 5.1))
		chapter_acid_guard_pickup = _create_special_equipment_prop("SurfaceAcidGuard", "acid_suit", "裝備防腐蝕模組", Vector3(13.5, 0.05, 5.1))
	elif chapter_id == 5:
		_create_pickup("BlackSiteMedicalCache", "medkit", 40, Vector3(-12.0, 0.0, 13.0))
		_create_pickup("BlackSiteAmmoCache", "ammo", 36, Vector3(12.0, 0.0, -12.0))
		chapter_pulse_rifle_pickup = _create_special_equipment_prop("ArchivistPulseRifle", "pulse_rifle", "領取電磁步槍", Vector3(-13.4, 0.05, 5.1))
		chapter_acid_guard_pickup = _create_special_equipment_prop("ArchivistAcidGuard", "acid_suit", "裝備防腐蝕模組", Vector3(13.5, 0.05, 5.1))
func _create_pickup(item_name: String, supply_type: String, amount: int, spawn_position: Vector3, auto_collect: bool = true) -> Area3D:
	var pickup := Area3D.new()
	pickup.name = item_name
	pickup.set_script(PICKUP_SCRIPT)
	pickup.set("supply_type", supply_type)
	pickup.set("amount", amount)
	pickup.set("game_manager", self)
	pickup.set("auto_collect", auto_collect)
	pickup.position = spawn_position
	add_child(pickup)
	return pickup

func _create_special_equipment_prop(item_name: String, equipment_type: String, prompt: String, spawn_position: Vector3) -> Node3D:
	var prop := Node3D.new()
	prop.name = item_name
	prop.position = spawn_position
	add_child(prop)

	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.035, 0.09, 0.13) if equipment_type == "pulse_rifle" else Color(0.10, 0.22, 0.27)
	shell.metallic = 0.48
	shell.roughness = 0.34
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.16, 0.88, 0.96) if equipment_type == "pulse_rifle" else Color(0.22, 0.88, 0.76)
	glow.emission_enabled = true
	glow.emission = Color(0.12, 0.80, 1.0) if equipment_type == "pulse_rifle" else Color(0.08, 0.85, 0.68)
	glow.emission_energy_multiplier = 2.0

	var base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(0.88, 0.28, 0.62)
	base.mesh = base_mesh
	base.position.y = 0.18
	base.material_override = shell
	prop.add_child(base)

	if equipment_type == "pulse_rifle":
		var rail := MeshInstance3D.new()
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.12, 0.12, 0.72)
		rail.mesh = rail_mesh
		rail.position = Vector3(0.0, 0.40, 0.0)
		rail.material_override = glow
		prop.add_child(rail)
		for coil_z in [-0.20, 0.20]:
			var coil := MeshInstance3D.new()
			var coil_mesh := TorusMesh.new()
			coil_mesh.inner_radius = 0.07
			coil_mesh.outer_radius = 0.105
			coil.mesh = coil_mesh
			coil.rotation.x = PI * 0.5
			coil.position = Vector3(0.0, 0.40, coil_z)
			coil.material_override = glow
			prop.add_child(coil)
	else:
		var shield := MeshInstance3D.new()
		var shield_mesh := BoxMesh.new()
		shield_mesh.size = Vector3(0.50, 0.34, 0.11)
		shield.mesh = shield_mesh
		shield.position = Vector3(0.0, 0.39, -0.22)
		shield.material_override = glow
		prop.add_child(shield)
		var core := MeshInstance3D.new()
		var core_mesh := SphereMesh.new()
		core_mesh.radius = 0.12
		core_mesh.height = 0.24
		core.mesh = core_mesh
		core.position = Vector3(0.0, 0.42, -0.30)
		core.material_override = glow
		prop.add_child(core)

	var label := Label3D.new()
	label.text = "電磁步槍  /  EMP" if equipment_type == "pulse_rifle" else "防腐蝕模組  /  ACID GUARD"
	label.position = Vector3(0.0, 1.06, 0.0)
	label.font_size = 30
	label.pixel_size = 0.004
	label.outline_size = 7
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.56, 0.95, 1.0) if equipment_type == "pulse_rifle" else Color(0.58, 1.0, 0.82)
	prop.add_child(label)

	var halo := OmniLight3D.new()
	halo.light_color = Color(0.12, 0.78, 1.0) if equipment_type == "pulse_rifle" else Color(0.14, 0.95, 0.72)
	halo.light_energy = 0.9
	halo.omni_range = 3.1
	halo.position.y = 0.72
	prop.add_child(halo)

	interaction_points.append({"type": "special_equipment", "supply_type": equipment_type, "prompt": prompt, "position": prop.global_position, "node": prop, "used": false})
	return prop

func _spawn_story_items() -> void:
	if investigation_mode:
		_spawn_chapter_evidence()
		_spawn_investigation_clue()
		return
	match chapter_id:
		1:
			_spawn_story_prop("security_card", "SECURITY CARD", "取得安全門禁卡", Vector3(-9.4, 0.95, 6.7), Color(0.18, 0.58, 0.46))
			_spawn_story_prop("emergency_fuse", "EMERGENCY FUSE", "拿取備用保險絲", Vector3(9.6, 0.88, 6.4), Color(0.78, 0.60, 0.22))
			_spawn_story_prop("generator", "GENERATOR CONTROL", "安裝保險絲並啟動發電機", Vector3(-8.4, 0.82, -7.7), Color(0.75, 0.22, 0.12))
		2:
			_spawn_story_prop("security_card", "LAB ACCESS KEY", "取得研究所通行晶片", Vector3(-9.4, 0.95, 6.7), Color(0.12, 0.68, 0.88))
			_spawn_story_prop("emergency_fuse", "CRYO CANISTER", "取回冷卻啟動模組", Vector3(9.6, 0.88, 6.4), Color(0.34, 0.78, 0.92))
			_spawn_story_prop("generator", "PURGE CONTROL", "安裝冷卻模組並啟動淨化核心", Vector3(-8.4, 0.82, -7.7), Color(0.95, 0.42, 0.20))
		3:
			_spawn_story_prop("security_card", "STATION MASTER KEY", "取得站務控制鑰匙", Vector3(-9.4, 0.95, 6.7), Color(0.12, 0.68, 0.88))
			_spawn_story_prop("emergency_fuse", "TRACTION POWER CELL", "取回列車牽引電源", Vector3(9.6, 0.88, 6.4), Color(0.95, 0.60, 0.20))
			_spawn_story_prop("generator", "SIGNAL OVERRIDE", "插入電源並解除軌道封鎖", Vector3(-8.4, 0.82, -7.7), Color(0.98, 0.42, 0.18))
		4:
			_spawn_story_prop("security_card", "EVAC AUTHORIZATION", "取得地表撤離授權卡", Vector3(-9.4, 0.95, 6.7), Color(0.40, 0.78, 0.46))
			_spawn_story_prop("emergency_fuse", "ARMORED SHUTTLE BATTERY", "取回裝甲撤離車電池", Vector3(9.6, 0.88, 6.4), Color(0.98, 0.58, 0.18))
			_spawn_story_prop("generator", "EVAC GATE CONTROL", "安裝電池並啟動地表撤離閘門", Vector3(-8.4, 0.82, -7.7), Color(0.96, 0.34, 0.14))
		5:
			_spawn_story_prop("security_card", "DIRECTOR IDENTITY KEY", "取得研究主管身分金鑰", Vector3(-9.4, 0.95, 6.7), Color(0.44, 0.78, 1.0))
			_spawn_story_prop("emergency_fuse", "ARCHIVE POWER CELL", "取回封存主機電源核心", Vector3(9.6, 0.88, 6.4), Color(0.72, 0.56, 1.0))
			_spawn_story_prop("generator", "ARCHIVIST MASTER CONSOLE", "安裝電源核心並啟動 ARCHIVIST 主控台", Vector3(-8.4, 0.82, -7.7), Color(0.98, 0.58, 0.26))
	if chapter_id <= 4:
		_spawn_chapter_evidence()

func has_all_chapter_evidence() -> bool:
	for target_chapter in range(1, 5):
		if not _load_chapter_evidence_found(target_chapter):
			return false
	return true

func has_all_chapter_investigation_records() -> bool:
	for target_chapter in range(1, 5):
		if not _load_chapter_investigation_found(target_chapter):
			return false
	return true

func _get_chapter_evidence_record() -> Dictionary:
	return _get_chapter_evidence_record_for(chapter_id)

func get_final_choice() -> String:
	var progress := ConfigFile.new()
	if progress.load("user://quarantine_final_choice.cfg") != OK:
		return ""
	var choice := String(progress.get_value("ending", "choice", ""))
	return choice if choice == "destroy" or choice == "takeover" else ""

func save_final_choice(choice: String) -> bool:
	if choice != "destroy" and choice != "takeover":
		return false
	if get_final_choice() != "":
		return false
	var progress := ConfigFile.new()
	var load_error := progress.load("user://quarantine_final_choice.cfg")
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_warning("Could not load final choice; existing data was left unchanged.")
		return false
	progress.set_value("ending", "choice", choice)
	var save_error := progress.save("user://quarantine_final_choice.cfg")
	if save_error != OK:
		push_warning("Could not save final choice: %s" % error_string(save_error))
		return false
	return true

func _get_final_choice_record_message(choice: String) -> String:
	match choice:
		"destroy":
			return "最終決定：摧毀 ARCHIVIST。主控核心與自動培養權限已永久切斷，所有封存資料保留在公開證據副本中。"
		"takeover":
			return "最終決定：接管 ARCHIVIST。你以新管理權限凍結實驗與自動指令，並成為唯一能解鎖原始封存資料的人。"
		_:
			return "尚未作出最終決定。完成第五章後，研究主管的全息訊息將交由你選擇最後的權限歸屬。"

func get_chapter_evidence_archive() -> Array[Dictionary]:
	var archive: Array[Dictionary] = []
	for target_chapter in range(1, 5):
		var record: Dictionary = _get_chapter_evidence_record_for(target_chapter)
		var investigation_record := _get_chapter_investigation_record(target_chapter)
		record["chapter"] = target_chapter
		record["collected"] = _load_chapter_evidence_found(target_chapter)
		record["investigation_title"] = String(investigation_record.get("title", ""))
		record["investigation_message"] = String(investigation_record.get("message", ""))
		record["investigation_collected"] = _load_chapter_investigation_found(target_chapter)
		archive.append(record)
	var final_choice := get_final_choice()
	archive.append({
		"chapter": 5,
		"title": "FINAL CHOICE  /  THE LAST AUTHORITY",
		"message": _get_final_choice_record_message(final_choice),
		"missing_message": _get_final_choice_record_message(""),
		"final_choice": final_choice,
		"collected": final_choice != "",
		"investigation_title": "",
		"investigation_message": "",
		"investigation_collected": false
	})
	return archive

func _get_chapter_investigation_record(target_chapter: int) -> Dictionary:
	match target_chapter:
		1:
			return {
				"title": "INTAKE ADDENDUM",
				"prompt": "讀取收治表修訂附錄",
				"message": "原始收治表的簽核欄遭刪除；修訂紀錄顯示代碼 R-17 在轉送前改寫了病患分類。",
				"color": Color(0.78, 0.86, 0.54)
			}
		2:
			return {
				"title": "OMEGA TRANSFER ORDER",
				"prompt": "讀取 Ω 樣本轉送附錄",
				"message": "Ω 樣本的培養批次早於零號病患轉入日期；收件單位欄被替換成「內部保管」。",
				"color": Color(0.38, 0.82, 0.94)
			}
		3:
			return {
				"title": "PLATFORM 04 CACHE",
				"prompt": "讀取第四月台路由快取",
				"message": "列車目的地在抵達前被覆寫；路由封包來源不是車站，而是研究所內部伺服器。",
				"color": Color(0.98, 0.70, 0.36)
			}
		_:
			return {
				"title": "ARCHIVIST RECEIPT",
				"prompt": "讀取撤離授權回執",
				"message": "撤離授權的接收端不是救援中心；封包確認回執只留下代號 ARCHIVIST。",
				"color": Color(0.74, 0.88, 0.62)
			}

func _load_chapter_investigation_found(target_chapter: int) -> bool:
	var progress := ConfigFile.new()
	if progress.load(CHAPTER_INVESTIGATION_SAVE_PATH) != OK:
		return false
	return bool(progress.get_value("investigation", "chapter_%d_found" % target_chapter, false))

func _save_chapter_investigation_found(target_chapter: int) -> void:
	var progress := ConfigFile.new()
	var load_error := progress.load(CHAPTER_INVESTIGATION_SAVE_PATH)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_warning("Could not load investigation progress; existing file was left unchanged.")
		return
	progress.set_value("investigation", "chapter_%d_found" % target_chapter, true)
	var save_error := progress.save(CHAPTER_INVESTIGATION_SAVE_PATH)
	if save_error != OK:
		push_warning("Could not save investigation progress: %s" % error_string(save_error))
		return
	_refresh_campaign_unlocks()

func _spawn_investigation_clue() -> void:
	if _load_chapter_investigation_found(chapter_id):
		return
	var clue := _get_chapter_investigation_record(chapter_id)
	var primary_record := _get_chapter_evidence_record_for(chapter_id)
	if clue.is_empty() or primary_record.is_empty():
		return
	var clue_position: Vector3 = primary_record["position"] + Vector3(-1.45, 0.0, 1.65)
	_spawn_story_prop(
		"investigation_log",
		String(clue["title"]),
		String(clue["prompt"]),
		clue_position,
		clue["color"]
	)

func _get_chapter_evidence_record_for(target_chapter: int) -> Dictionary:
	match target_chapter:
		1:
			return {
				"title": "NURSE LOG",
				"prompt": "讀取護理站值班紀錄",
				"message": "護理紀錄：零號病患轉入前，已被標記為非自然感染。",
				"position": Vector3(13.1, 0.78, -12.0),
				"color": Color(0.45, 0.88, 0.68)
			}
		2:
			return {
				"title": "OMEGA FILE",
				"prompt": "讀取 Ω 實驗研究紀錄",
				"message": "研究紀錄：Ω 並非首例，感染載體在事件前已完成培養。",
				"position": Vector3(13.0, 0.78, -12.0),
				"color": Color(0.32, 0.82, 0.96)
			}
		3:
			return {
				"title": "TRANSIT LOG",
				"prompt": "讀取列車調度紀錄",
				"message": "調度紀錄：撤離列車收到加密指令，改道至地下第四月台。",
				"position": Vector3(12.8, 0.78, -14.0),
				"color": Color(1.0, 0.66, 0.28)
			}
		_:
			return {
				"title": "COMMAND LOG",
				"prompt": "讀取撤離指揮紀錄",
				"message": "指揮紀錄：最終撤離授權，來自已失聯的研究主管。",
				"position": Vector3(12.8, 0.78, -12.8),
				"color": Color(0.76, 0.86, 0.48)
			}

func _load_chapter_evidence_found(target_chapter: int) -> bool:
	var evidence_progress := ConfigFile.new()
	if evidence_progress.load(CHAPTER_EVIDENCE_SAVE_PATH) != OK:
		return false
	return bool(evidence_progress.get_value("evidence", "chapter_%d_found" % target_chapter, false))

func _save_chapter_evidence_found(target_chapter: int) -> void:
	var evidence_progress := ConfigFile.new()
	var load_error := evidence_progress.load(CHAPTER_EVIDENCE_SAVE_PATH)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_warning("Could not load chapter evidence progress; existing file was left unchanged.")
		return
	evidence_progress.set_value("evidence", "chapter_%d_found" % target_chapter, true)
	var save_error := evidence_progress.save(CHAPTER_EVIDENCE_SAVE_PATH)
	if save_error != OK:
		push_warning("Could not save chapter evidence progress: %s" % error_string(save_error))

func _spawn_chapter_evidence() -> void:
	if chapter_evidence_found:
		return
	var evidence_record := _get_chapter_evidence_record()
	if evidence_record.is_empty():
		return
	_spawn_story_prop(
		"evidence_log",
		String(evidence_record["title"]),
		String(evidence_record["prompt"]),
		evidence_record["position"],
		evidence_record["color"]
	)

func _spawn_story_prop(item_type: String, title: String, prompt: String, position: Vector3, color: Color) -> void:
	var prop := Node3D.new()
	prop.name = title.replace(" ", "")
	prop.position = position
	add_child(prop)
	var item := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	if item_type == "security_card":
		mesh.size = Vector3(0.38, 0.055, 0.25)
	elif item_type == "emergency_fuse":
		mesh.size = Vector3(0.18, 0.42, 0.18)
	elif item_type == "evidence_log":
		mesh.size = Vector3(0.46, 0.30, 0.08)
	elif item_type == "investigation_log":
		mesh.size = Vector3(0.40, 0.26, 0.08)
	else:
		mesh.size = Vector3(0.74, 0.85, 0.24)
	item.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.38
	material.roughness = 0.42
	material.emission_enabled = true
	material.emission = color * 0.35
	item.material_override = material
	prop.add_child(item)

	var halo := OmniLight3D.new()
	halo.light_color = color
	halo.light_energy = 0.65
	halo.omni_range = 2.2
	prop.add_child(halo)

	var label := Label3D.new()
	label.text = title
	label.position = Vector3(0.0, 0.72, 0.0)
	label.font_size = 26
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = color.lightened(0.25)
	label.outline_size = 5
	label.pixel_size = 0.004
	prop.add_child(label)
	interaction_points.append({"type": item_type, "prompt": prompt, "position": position, "node": prop, "used": false})

func _restore_emergency_power() -> void:
	for light in get_tree().get_nodes_in_group("emergency_lights"):
		if is_instance_valid(light) and light is OmniLight3D:
			(light as OmniLight3D).light_energy = 1.35
	_open_exit_if_ready()
	_update_hud()

func _spawn_exit() -> void:
	exit_area = Area3D.new()
	exit_area.name = "ExtractionZone"
	exit_area.position = Vector3(0.0, 1.0, -21.3)
	exit_area.collision_layer = 0
	exit_area.collision_mask = 1
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6.2, 2.6, 2.6)
	shape_node.shape = shape
	exit_area.add_child(shape_node)
	add_child(exit_area)
	exit_area.body_entered.connect(_on_exit_body_entered)


func _spawn_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUDLayer"
	add_child(layer)
	hud = Control.new()
	hud.name = "MobileHUD"
	hud.set_script(HUD_SCRIPT)
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.set("game_manager", self)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)
	if autopilot_enabled:
		hud.call("set_autopilot_state", true, "自動演示啟動：正在執行第一章")


func _player_inside_extraction_zone() -> bool:
	if not is_instance_valid(player) or not is_instance_valid(exit_area):
		return false
	var local_position := exit_area.to_local(player.global_position)
	return absf(local_position.x) <= 3.1 and absf(local_position.y) <= 1.3 and absf(local_position.z) <= 1.3


func _autopilot_extraction_stop_distance() -> float:
	# Aim for the center while the wider extraction volume provides a margin
	# for Web frame timing and character collision movement.
	return 0.45


func _on_exit_body_entered(body: Node3D) -> void:
	if body != player or game_finished:
		return
	if not generator_active:
		_set_feedback("撤離閘門尚未供電 — 啟動發電機", 2.3)
	elif remaining_infected > 0:
		_set_feedback("隔離病房仍有感染者 — 清除剩餘威脅", 2.3)
	else:
		_finish_game(true, true)

func on_infected_killed(infected: Node3D = null) -> void:
	# Release a dying AUTO target before its node enters deferred deletion.
	if is_instance_valid(infected) and autopilot_combat_target == infected:
		if autopilot_enabled:
			_autopilot_log("TARGET_RELEASE", "%s entered death cleanup; combat reference cleared" % String(infected.name))
		autopilot_combat_target = null
		autopilot_combat_target_lost_sight_timer = 0.0
		autopilot_combat_target_lock_timer = 0.0
		autopilot_camera_aim_active = false
		autopilot_camera_aim_point = Vector3.ZERO
		autopilot_trace_last_target_id = 0
		if autopilot_enabled:
			_autopilot_stop_movement()
	remaining_infected = maxi(0, remaining_infected - 1)
	_set_feedback("感染者已擊倒 — 剩餘威脅 %d" % remaining_infected, 1.6)
	_open_exit_if_ready()
	_update_hud()

func _open_exit_if_ready() -> void:
	if generator_active and remaining_infected <= 0:
		_open_gate(exit_gate, 3.6)
		var exit_message := ""
		match chapter_id:
			1:
				exit_message = "所有條件完成 — 隔離閘門已開啟，前往撤離點！"
			2:
				exit_message = "淨化完成 — 地下研究所緊急出口已開啟！"
			3:
				exit_message = "軌道封鎖解除 — 通往地表的月台出口已開啟！"
			4:
				exit_message = "最終封鎖解除 — 裝甲撤離區已開啟！"
			5:
				exit_message = "ARCHIVIST 核心已失效 — 原始封存主機艙門已開啟！"
		_set_feedback(exit_message, 3.0)
func on_player_status_changed() -> void:
	_update_hud()

func on_player_died() -> void:
	_finish_game(false)

func _finish_game(victory: bool, extraction_reached: bool = false) -> void:
	if game_finished:
		return
	if game_paused:
		set_game_paused(false)
	game_finished = true
	autopilot_last_finish_victory = victory
	autopilot_chapter_one_won = autopilot_enabled and victory and chapter_id < 4
	if victory and chapter_id < 4:
		_save_chapter_unlocked(chapter_id + 1)
	# Clear every movement source at the result boundary, for both victory and
	# defeat. The child AnimationPlayer must also be frozen on an idle pose.
	_autopilot_stop_movement()
	keyboard_move_vector = Vector2.ZERO
	pressed_move_keys.clear()
	sprint_pressed = false
	if is_instance_valid(player):
		player.velocity = Vector3.ZERO
		if player.has_method("stop_locomotion_animation"):
			player.call("stop_locomotion_animation")
	if autopilot_enabled and victory and extraction_reached:
		_autopilot_log("EXIT_ZONE_REACHED", "chapter %d extraction trigger accepted" % chapter_id)
	if autopilot_enabled and victory and chapter_id == 4:
		_autopilot_log("COMPLETE", "chapters 1 through 4 cleared")
		autopilot_enabled = false
		get_tree().set_meta("quarantine_autopilot", false)
		autopilot_camera_aim_active = false
		_telemetry_send_pending()
		if is_instance_valid(hud):
			hud.call("set_autopilot_state", false, "四個章節全部完成：CAMPAIGN COMPLETE")
	if is_instance_valid(player):
		player.set_physics_process(false)
		player.set_process(false)
	var secret_ending_unlocked := victory and extraction_reached and chapter_id == 4 and has_all_chapter_evidence()
	if is_instance_valid(hud):
		hud.call("show_end_screen", victory, chapter_id, chapter2_unlocked, chapter3_unlocked, chapter4_unlocked, secret_ending_unlocked)
func _set_feedback(message: String, duration: float = 2.0) -> void:
	if is_instance_valid(hud):
		hud.call("set_reload_feedback", message)
		hud.set("feedback_timer", duration)

func _update_hud() -> void:
	if not is_instance_valid(hud):
		return
	if is_instance_valid(player):
		var active_ammo := int(player.call("get_active_ammo"))
		var active_reserve := int(player.call("get_active_reserve_ammo"))
		var active_name := String(player.call("get_active_weapon_name"))
		hud.call("set_status", int(player.get("health")), active_ammo, active_reserve, remaining_infected, active_name)
	var chapter_title := ""
	match chapter_id:
		1:
			chapter_title = "CHAPTER 01  /  ZERO WARD"
		2:
			chapter_title = "CHAPTER 02  /  UNDERGROUND LAB"
		3:
			chapter_title = "CHAPTER 03  /  TRANSIT HUB"
		4:
			chapter_title = "CHAPTER 04  /  SURFACE EVACUATION"
		5:
			chapter_title = "CHAPTER 05  /  DIRECTOR BLACK SITE"
	if investigation_mode:
		chapter_title += "  /  INVESTIGATION"
	hud.call("set_chapter", chapter_title + "  ·  " + get_difficulty_name())
	var objective := ""
	if investigation_mode:
		objective = "調查回訪：探索本章支線區域，尋找發光的調查附錄；按 E 封存新線索"
	elif boss_reward_available and not boss_reward_claimed:
		objective = "可選補給：開啟 Boss 戰利品箱，取得額外醫療包與彈藥"
	elif not has_access_card:
		match chapter_id:
			1:
				objective = "任務 1：進入 TRIAGE 護理站，尋找安全門禁卡"
			2:
				objective = "任務 1：進入 SECURITY 保全控制室，尋找通行晶片"
			3:
				objective = "任務 1：進入 STAFF CONTROL 站務室，尋找站務控制鑰匙"
			4:
				objective = "任務 1：進入 COMMAND 撤離指揮所，取得撤離授權卡"
			5:
				objective = "任務 1：進入 IDENTITY CONTROL，取得研究主管身分金鑰"
	elif not has_emergency_fuse and not generator_active:
		match chapter_id:
			1:
				objective = "任務 2：進入 RECORDS 記錄室，取回備用保險絲"
			2:
				objective = "任務 2：進入 CRYO 低溫樣本庫，取回冷卻啟動模組"
			3:
				objective = "任務 2：進入 PLATFORM 月台電源庫，取回列車牽引電源"
			4:
				objective = "任務 2：進入 FUEL DEPOT 補給區，取回裝甲撤離車電池"
			5:
				objective = "任務 2：進入 PRE-INCIDENT SPECIMENS，取回封存主機電源核心"
	elif has_emergency_fuse:
		match chapter_id:
			1:
				objective = "任務 3：前往 GENERATOR 發電機室，安裝保險絲"
			2:
				objective = "任務 3：前往 PURGE 淨化控制室，啟動淨化核心"
			3:
				objective = "任務 3：前往 SIGNAL CONTROL 軌道訊號室，解除封鎖"
			4:
				objective = "任務 3：前往 EVAC GATE CONTROL，啟動地表撤離閘門"
			5:
				objective = "任務 3：前往 POWER RELAY，啟動 ARCHIVIST 主控台"
	elif generator_active and remaining_infected > 0:
		match chapter_id:
			1:
				objective = "任務 4：擊敗病房統領並清除隔離病房感染者（剩餘 %d）" % remaining_infected
			2:
				objective = "任務 4：擊敗實驗體 Ω 並清除研究所感染者（剩餘 %d）" % remaining_infected
			3:
				objective = "任務 4：擊敗地鐵站暴君並清除月台感染者（剩餘 %d）" % remaining_infected
			4:
				objective = "任務 4：擊敗地表變異體 Ω-Prime 並清除封鎖線感染者（剩餘 %d）" % remaining_infected
			5:
				objective = "任務 4：擊敗 ARCHIVIST 核心守衛與所有伺服器哨兵（剩餘 %d）" % remaining_infected
	elif generator_active and remaining_infected <= 0:
		match chapter_id:
			1:
				objective = "任務 5：撤離閘門已開啟，前往零號病房出口"
			2:
				objective = "任務 5：前往緊急出口，離開地下研究所"
			3:
				objective = "任務 5：軌道封鎖已解除，前往地表出口"
			4:
				objective = "任務 5：最終撤離閘門已開啟，進入裝甲撤離區"
			5:
				objective = "任務 5：走廊盡頭，進入原始封存主機艙"
	hud.call("set_objective", objective)
	hud.call("set_mission_progress", chapter_id, has_access_card, has_emergency_fuse, generator_active, remaining_infected, game_finished)
	_update_backpack_hud()