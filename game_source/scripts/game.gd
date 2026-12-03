extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ENEMY_SCRIPT = preload("res://scripts/infected.gd")
const HUD_SCRIPT = preload("res://scripts/mobile_hud.gd")
const PICKUP_SCRIPT = preload("res://scripts/pickup.gd")
const PAUSE_INPUT_SCRIPT = preload("res://scripts/pause_input.gd")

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

func _ready() -> void:
	difficulty_id = clampi(int(get_tree().get_meta("quarantine_difficulty", 0)), 0, 2)
	get_tree().set_meta("quarantine_difficulty", difficulty_id)
	_setup_input_actions()
	_create_pause_input_router()
	_build_environment()
	_build_chapter_layout()
	_spawn_player()
	_spawn_camera()
	_spawn_infected()
	_spawn_pickups()
	_spawn_story_items()
	_spawn_exit()
	_spawn_hud()
	_update_hud()
	_set_feedback("CHAPTER 01  /  ZERO WARD — 搜尋安全卡，找到撤離路線", 3.5)

func _process(_delta: float) -> void:
	if game_paused:
		return
	if is_instance_valid(player) and is_instance_valid(camera):
		# Slight right-shoulder framing keeps the survivor and shotgun visible while
		# the center reticle remains the exact firing direction.
		var camera_offset := Vector3(0.58, 2.35, 5.45).rotated(Vector3.RIGHT, camera_pitch).rotated(Vector3.UP, camera_yaw)
		camera.global_position = player.global_position + camera_offset
		var camera_forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
		# Aim toward a distant point rather than just in front of the player's feet.
		# This keeps the crosshair near chest height at long shotgun ranges.
		camera.look_at(player.global_position + Vector3(0.16, 1.20, 0.0) + camera_forward * 20.0)

	_update_navigation_hint()
	var next_prompt := ""
	var nearest_index := _nearest_interaction_index(3.1)
	if nearest_index >= 0:
		next_prompt = "E / USE   " + String(interaction_points[nearest_index]["prompt"])
	if next_prompt != last_interaction_prompt:
		last_interaction_prompt = next_prompt
		if is_instance_valid(hud):
			hud.call("set_interaction_prompt", next_prompt)

func _input(event: InputEvent) -> void:
	# Browser builds can miss the first canvas click; the player also listens
	# independently, and Space provides a keyboard fallback.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		request_player_fire()
	elif event is InputEventKey and event.pressed and not event.echo:
		var fire_key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if fire_key == KEY_SPACE:
			request_player_fire()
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

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		pressed_move_keys.clear()
		keyboard_move_vector = Vector2.ZERO
		sprint_pressed = false

func _apply_camera_motion(relative_motion: Vector2) -> void:
	# Dragging the mouse right turns the view and the character's forward
	# movement basis to the right (positive yaw).
	camera_yaw = wrapf(camera_yaw + relative_motion.x * 0.006, -PI, PI)
	camera_pitch = clampf(camera_pitch - relative_motion.y * 0.003, -0.12, 0.22)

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

func request_player_fire() -> void:
	if not game_finished and not game_paused and is_instance_valid(player) and player.has_method("request_fire"):
		player.call("request_fire")


func request_player_reload() -> void:
	if not game_finished and not game_paused and is_instance_valid(player):
		player.call("reload_weapon")

func cycle_weapon() -> void:
	if not is_instance_valid(player):
		return
	var weapon_order: Array[String] = ["shotgun", "pistol", "knife"]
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
	game_paused = false
	get_tree().paused = false
	get_tree().reload_current_scene()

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
		hud.call("show_boss_health", "病房統領", int(boss_node.get("health")), int(boss_node.get("max_health")), int(boss_node.get("boss_phase")))
	_set_feedback("章節 Boss 登場：病房統領！紅色警戒圈出現時立刻離開範圍", 3.4)

func on_boss_health_changed(boss_node: Node3D) -> void:
	if not chapter_boss_active or boss_node != chapter_boss or not is_instance_valid(hud):
		return
	hud.call("update_boss_health", "病房統領", int(boss_node.get("health")), int(boss_node.get("max_health")), int(boss_node.get("boss_phase")))

func on_boss_phase_changed(boss_node: Node3D, phase: int) -> void:
	if not chapter_boss_active or boss_node != chapter_boss:
		return
	on_boss_health_changed(boss_node)
	match phase:
		2:
			_set_feedback("病房統領進入第二階段：衝鋒！注意側向閃避", 2.8)
		3:
			_set_feedback("病房統領進入最終階段：狂暴震地與連續衝鋒！", 3.0)

func on_boss_defeated(boss_node: Node3D) -> void:
	if boss_node != chapter_boss:
		return
	chapter_boss_active = false
	if is_instance_valid(hud):
		hud.call("hide_boss_health")
	_set_feedback("病房統領已擊倒！繼續清除隔離病房的感染者", 3.2)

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
	var active_name := String(player.call("get_active_weapon_name")) if is_instance_valid(player) else "散彈槍"
	var active_id := String(player.get("current_weapon")) if is_instance_valid(player) else "shotgun"
	hud.call("set_backpack_data", inventory_medkits, inventory_capacity, shotgun_reserve, active_name, shotgun_ammo, pistol_ammo, pistol_reserve, active_id, has_access_card, has_emergency_fuse)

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
			_set_feedback("取得安全門禁卡 — RECORDS 記錄室已解鎖", 3.0)
		"emergency_fuse":
			has_emergency_fuse = true
			interaction_points[nearest_index]["used"] = true
			_remove_story_prop(point)
			_set_feedback("取得備用保險絲 — 前往 GENERATOR 發電機室", 3.0)
		"generator":
			if generator_active:
				_set_feedback("緊急電力已恢復", 1.8)
			elif not has_emergency_fuse:
				_set_feedback("發電機缺少保險絲 — 先到 RECORDS 找備用品", 2.4)
			else:
				generator_active = true
				has_emergency_fuse = false
				interaction_points[nearest_index]["used"] = true
				_remove_story_prop(point)
				# The final ward encounter stays dormant until emergency power is restored.
				if is_instance_valid(chapter_boss) and chapter_boss.has_method("set_boss_unlocked"):
					chapter_boss.call("set_boss_unlocked", true)
				_restore_emergency_power()
				_set_feedback("發電機啟動！病房統領甦醒 — Boss 戰開始！注意紅色警戒圈", 3.5)
	_update_hud()

func _get_navigation_target() -> Dictionary:
	if not is_instance_valid(player) or game_finished:
		return {}

	if not has_access_card:
		return {"position": Vector3(-9.4, 0.95, 6.7), "label": "安全卡"}
	if not has_emergency_fuse and not generator_active:
		return {"position": Vector3(9.6, 0.88, 6.4), "label": "備用保險絲"}
	if has_emergency_fuse:
		return {"position": Vector3(-8.4, 0.82, -7.7), "label": "發電機"}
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
		return {"position": Vector3(0.0, 0.0, -15.8), "label": "隔離病房"}
	if generator_active and remaining_infected <= 0:
		return {"position": Vector3(0.0, 1.0, -21.3), "label": "撤離點"}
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
	if distance > 1.8:
		var world_direction := direction / distance
		var camera_forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
		var camera_right := Vector3(cos(camera_yaw), 0.0, sin(camera_yaw))
		var relative_angle := atan2(world_direction.dot(camera_right), world_direction.dot(camera_forward))
		var direction_index := roundi(relative_angle / (PI / 4.0))
		var arrows: Array[String] = ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
		arrow = arrows[posmod(direction_index, arrows.size())]
	var target_label := String(target_info["label"])
	var hint := "導航  %s  %s  %dm" % [arrow, target_label, roundi(distance)]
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
	environment.background_color = Color(0.022, 0.030, 0.032)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.68, 0.74, 0.71)
	environment.ambient_light_energy = 1.22
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.37, 0.45, 0.42)
	environment.fog_density = 0.0026
	environment.glow_enabled = true
	environment.glow_intensity = 0.28
	environment.glow_bloom = 0.06
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.18
	environment.adjustment_contrast = 1.015
	environment.adjustment_saturation = 1.03
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -25.0, 0.0)
	sun.light_color = Color(0.78, 0.88, 0.84)
	sun.light_energy = 0.68
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 42.0
	add_child(sun)


func _build_chapter_layout() -> void:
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
	_make_box("Triage cabinet", Vector3(0.85, 2.0, 0.62), Vector3(-13.6, 1.0, 6.1), dark_material, false)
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
	_make_box("Isolation curtain", Vector3(5.2, 2.35, 0.09), Vector3(0.0, 1.35, -14.7), Color(0.16, 0.23, 0.22), false)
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

	# Scattered blood smears and warning marks.
	_make_box("Blood smear A", Vector3(1.1, 0.012, 0.42), Vector3(-1.2, 0.012, 3.0), Color(0.22, 0.035, 0.028), false)
	_make_box("Blood smear B", Vector3(0.75, 0.012, 0.26), Vector3(0.95, 0.013, -12.2), Color(0.25, 0.04, 0.026), false)
	_make_box("Hazard stripe", Vector3(5.8, 0.018, 0.14), Vector3(0.0, 0.016, -18.0), Color(0.62, 0.38, 0.10), false)

func _create_arch(x: float, z: float, color: Color) -> void:
	_make_box("Door frame post", Vector3(0.46, 3.45, 0.34), Vector3(x, 1.72, z - 1.82), color, false)
	_make_box("Door frame post", Vector3(0.46, 3.45, 0.34), Vector3(x, 1.72, z + 1.82), color, false)
	_make_box("Door frame header", Vector3(0.46, 0.34, 3.95), Vector3(x, 3.38, z), color, false)

func _add_bed(center: Vector3, fabric_color: Color) -> void:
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


func _make_box(object_name: String, size: Vector3, position: Vector3, color: Color, solid: bool = true) -> Node3D:
	var holder: Node3D = StaticBody3D.new() if solid else Node3D.new()
	holder.name = object_name
	holder.position = position
	add_child(holder)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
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
	camera.fov = 70.0
	camera.near = 0.08
	add_child(camera)
	camera.global_position = player.global_position + Vector3(0.0, 3.1, 6.2)
	camera.look_at(player.global_position + Vector3(0.0, 1.15, -2.0), Vector3.UP)

func _spawn_infected() -> void:
	var enemy_specs: Array[Dictionary] = [
		{"name": "TriageShambler", "position": Vector3(-9.2, 0.05, 8.8), "variant": "shambler"},
		{"name": "RecordsRunner", "position": Vector3(9.5, 0.05, 9.0), "variant": "runner"},
		{"name": "SupplyWalker", "position": Vector3(9.3, 0.05, -8.0), "variant": "shambler"},
		{"name": "GeneratorBrute", "position": Vector3(-9.0, 0.05, -8.7), "variant": "brute"},
		{"name": "IsolationPatient", "position": Vector3(-1.8, 0.05, -15.3), "variant": "runner"},
		{"name": "WardBrute", "position": Vector3(1.7, 0.05, -16.5), "variant": "brute", "elite": true, "boss": true}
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
		infected.set("player", player)
		infected.set("game_manager", self)
		infected.position = spec["position"]
		add_child(infected)
		if bool(spec.get("boss", false)):
			chapter_boss = infected

func _spawn_pickups() -> void:
	_create_pickup("TriageMedicalKit", "medkit", 35, Vector3(-11.4, 0.0, 6.0))
	_create_pickup("StorageShellCache", "ammo", 24, Vector3(11.3, 0.0, -6.8))
	_create_pickup("StoragePistolAmmo", "pistol_ammo", 24, Vector3(12.8, 0.0, -10.2))

func _create_pickup(item_name: String, supply_type: String, amount: int, spawn_position: Vector3) -> void:
	var pickup := Area3D.new()
	pickup.name = item_name
	pickup.set_script(PICKUP_SCRIPT)
	pickup.set("supply_type", supply_type)
	pickup.set("amount", amount)
	pickup.set("game_manager", self)
	pickup.position = spawn_position
	add_child(pickup)

func _spawn_story_items() -> void:
	_spawn_story_prop("security_card", "SECURITY CARD", "取得安全門禁卡", Vector3(-9.4, 0.95, 6.7), Color(0.18, 0.58, 0.46))
	_spawn_story_prop("emergency_fuse", "EMERGENCY FUSE", "拿取備用保險絲", Vector3(9.6, 0.88, 6.4), Color(0.78, 0.60, 0.22))
	_spawn_story_prop("generator", "GENERATOR CONTROL", "安裝保險絲並啟動發電機", Vector3(-8.4, 0.82, -7.7), Color(0.75, 0.22, 0.12))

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
	shape.size = Vector3(6.2, 2.6, 1.5)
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


func _on_exit_body_entered(body: Node3D) -> void:
	if body != player or game_finished:
		return
	if not generator_active:
		_set_feedback("撤離閘門尚未供電 — 啟動發電機", 2.3)
	elif remaining_infected > 0:
		_set_feedback("隔離病房仍有感染者 — 清除剩餘威脅", 2.3)
	else:
		_finish_game(true)

func on_infected_killed() -> void:
	remaining_infected = maxi(0, remaining_infected - 1)
	_set_feedback("感染者已擊倒 — 剩餘威脅 %d" % remaining_infected, 1.6)
	_open_exit_if_ready()
	_update_hud()

func _open_exit_if_ready() -> void:
	if generator_active and remaining_infected <= 0:
		_open_gate(exit_gate, 3.6)
		_set_feedback("所有條件完成 — 隔離閘門已開啟，前往撤離點！", 3.0)

func on_player_status_changed() -> void:
	_update_hud()

func on_player_died() -> void:
	_finish_game(false)

func _finish_game(victory: bool) -> void:
	if game_finished:
		return
	if game_paused:
		set_game_paused(false)
	game_finished = true
	if is_instance_valid(player):
		player.set_physics_process(false)
		player.set_process(false)
	if is_instance_valid(hud):
		hud.call("show_end_screen", victory)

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
	hud.call("set_chapter", "CHAPTER 01  /  ZERO WARD  ·  " + get_difficulty_name())
	var objective := ""
	if not has_access_card:
		objective = "任務 1：進入 TRIAGE 護理站，尋找安全門禁卡"
	elif not has_emergency_fuse and not generator_active:
		objective = "任務 2：進入 RECORDS 記錄室，取回備用保險絲"
	elif has_emergency_fuse:
		objective = "任務 3：前往 GENERATOR 發電機室，安裝保險絲"
	elif generator_active and remaining_infected > 0:
		objective = "任務 4：清除隔離病房感染者（剩餘 %d）" % remaining_infected
	elif generator_active and remaining_infected <= 0:
		objective = "任務 5：撤離閘門已開啟，前往出口"
	hud.call("set_objective", objective)
	_update_backpack_hud()
