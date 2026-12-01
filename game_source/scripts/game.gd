extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ENEMY_SCRIPT = preload("res://scripts/infected.gd")
const HUD_SCRIPT = preload("res://scripts/mobile_hud.gd")
const PICKUP_SCRIPT = preload("res://scripts/pickup.gd")

var player: CharacterBody3D
var camera: Camera3D
var hud: Control
var remaining_infected: int = 3
var game_finished: bool = false
var exit_area: Area3D
var exit_material: StandardMaterial3D
var camera_yaw: float = 0.0
var camera_pitch: float = 0.0
var keyboard_move_vector: Vector2 = Vector2.ZERO
var pressed_move_keys: Dictionary = {}
var input_debug_label: Label

func _ready() -> void:
	_setup_input_actions()
	_build_environment()
	_spawn_player()
	_spawn_camera()
	_spawn_infected()
	_spawn_pickups()
	_spawn_exit()
	_spawn_hud()
	_spawn_input_debug_overlay()
	_update_hud()

func _process(_delta: float) -> void:
	if is_instance_valid(player) and is_instance_valid(camera):
		var camera_offset := Vector3(0.0, 2.65, 6.2).rotated(Vector3.RIGHT, camera_pitch).rotated(Vector3.UP, camera_yaw)
		camera.global_position = player.global_position + camera_offset
		var camera_forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
		camera.look_at(player.global_position + Vector3(0.0, 1.2, 0.0) + camera_forward * 2.0, Vector3.UP)
	if is_instance_valid(input_debug_label):
		var w_state := "ON" if pressed_move_keys.has(KEY_W) or pressed_move_keys.has(KEY_UP) else "--"
		var a_state := "ON" if pressed_move_keys.has(KEY_A) or pressed_move_keys.has(KEY_LEFT) else "--"
		var s_state := "ON" if pressed_move_keys.has(KEY_S) or pressed_move_keys.has(KEY_DOWN) else "--"
		var d_state := "ON" if pressed_move_keys.has(KEY_D) or pressed_move_keys.has(KEY_RIGHT) else "--"
		input_debug_label.text = "KEY INPUT  W:%s  A:%s  S:%s  D:%s\\nMOVE VECTOR  X:%+.2f  Y:%+.2f" % [w_state, a_state, s_state, d_state, keyboard_move_vector.x, keyboard_move_vector.y]

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key_code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
			if event.pressed:
				pressed_move_keys[key_code] = true
			else:
				pressed_move_keys.erase(key_code)
			_refresh_keyboard_move_vector()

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

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		pressed_move_keys.clear()
		keyboard_move_vector = Vector2.ZERO

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_yaw = wrapf(camera_yaw - event.relative.x * 0.006, -PI, PI)
		camera_pitch = clampf(camera_pitch - event.relative.y * 0.003, -0.12, 0.22)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R or event.physical_keycode == KEY_R:
			request_player_reload()
			get_viewport().set_input_as_handled()
		elif game_finished and event.keycode == KEY_ENTER:
			get_tree().reload_current_scene()

func request_player_reload() -> void:
	if not game_finished and is_instance_valid(player):
		player.call("reload_weapon")

func on_player_reload_feedback(message: String) -> void:
	if is_instance_valid(hud):
		hud.call("set_reload_feedback", message)

func _setup_input_actions() -> void:
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_left", KEY_LEFT)
	_add_key_action("move_right", KEY_D)
	_add_key_action("move_right", KEY_RIGHT)
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_forward", KEY_UP)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_back", KEY_DOWN)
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
	environment.background_color = Color(0.025, 0.035, 0.04)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.28, 0.32, 0.34)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.environment = environment
	add_child(world_environment)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48.0, -25.0, 0.0)
	light.light_energy = 0.65
	light.shadow_enabled = true
	add_child(light)

	_make_box("Floor", Vector3(12.0, 0.5, 38.0), Vector3(0.0, -0.25, -1.0), Color(0.19, 0.21, 0.21))
	_make_box("Left wall", Vector3(0.55, 4.0, 38.0), Vector3(-6.0, 2.0, -1.0), Color(0.12, 0.15, 0.16))
	_make_box("Right wall", Vector3(0.55, 4.0, 38.0), Vector3(6.0, 2.0, -1.0), Color(0.12, 0.15, 0.16))
	_make_box("Back wall", Vector3(12.0, 4.0, 0.5), Vector3(0.0, 2.0, 18.0), Color(0.10, 0.13, 0.14))

	# Broken clinical partitions and crates create cover without blocking the main route.
	_make_box("Supply crate A", Vector3(1.7, 1.1, 1.2), Vector3(-3.5, 0.55, 1.5), Color(0.23, 0.25, 0.22))
	_make_box("Supply crate B", Vector3(1.3, 0.9, 1.1), Vector3(3.8, 0.45, -5.5), Color(0.24, 0.23, 0.19))
	_make_box("Broken partition", Vector3(0.35, 2.2, 3.0), Vector3(-2.8, 1.1, -10.0), Color(0.17, 0.20, 0.20))

	# Cold overhead lamps.
	for z_pos in [10.0, 2.0, -6.0, -13.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0.0, 3.25, z_pos)
		lamp.light_color = Color(0.62, 0.78, 0.82)
		lamp.light_energy = 1.0
		lamp.omni_range = 8.0
		lamp.omni_attenuation = 1.5
		add_child(lamp)
		_make_box("Ceiling lamp", Vector3(1.4, 0.08, 0.35), Vector3(0.0, 3.85, z_pos), Color(0.36, 0.49, 0.52), false)

func _make_box(object_name: String, size: Vector3, position: Vector3, color: Color, solid: bool = true) -> Node3D:
	var holder: Node3D
	if solid:
		holder = StaticBody3D.new()
	else:
		holder = Node3D.new()
	holder.name = object_name
	holder.position = position
	add_child(holder)

	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	mesh_instance.material_override = material
	holder.add_child(mesh_instance)

	if solid:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		holder.add_child(collision)
	return holder

func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PLAYER_SCRIPT)
	player.position = Vector3(0.0, 0.05, 10.0)
	player.set("game_manager", self)
	add_child(player)

func _spawn_camera() -> void:
	camera = Camera3D.new()
	camera.name = "FollowCamera"
	camera.current = true
	camera.fov = 72.0
	camera.near = 0.08
	add_child(camera)
	camera.global_position = player.global_position + Vector3(0.0, 3.1, 6.2)
	camera.look_at(player.global_position + Vector3(0.0, 1.15, -2.0), Vector3.UP)

func _spawn_infected() -> void:
	var spawn_points: Array[Vector3] = [Vector3(-1.0, 0.0, 1.0), Vector3(2.4, 0.0, -4.0), Vector3(-1.7, 0.0, -9.0)]
	for index in range(spawn_points.size()):
		var infected := CharacterBody3D.new()
		infected.name = "Infected_%d" % (index + 1)
		infected.set_script(ENEMY_SCRIPT)
		infected.position = spawn_points[index]
		infected.set("player", player)
		infected.set("game_manager", self)
		add_child(infected)

func _spawn_pickups() -> void:
	_create_pickup("Medical kit", "medkit", 35, Vector3(-4.25, 0.0, -7.0))
	_create_pickup("Ammo cache", "ammo", 24, Vector3(4.15, 0.0, -1.5))

func _create_pickup(item_name: String, supply_type: String, amount: int, spawn_position: Vector3) -> void:
	var pickup := Area3D.new()
	pickup.name = item_name.replace(" ", "")
	pickup.set_script(PICKUP_SCRIPT)
	pickup.set("supply_type", supply_type)
	pickup.set("amount", amount)
	pickup.set("game_manager", self)
	pickup.position = spawn_position
	add_child(pickup)


func _spawn_exit() -> void:
	var frame := _make_box("Exit frame", Vector3(3.6, 3.2, 0.45), Vector3(0.0, 1.6, -16.0), Color(0.16, 0.18, 0.18), false)
	var door := MeshInstance3D.new()
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(2.8, 2.6, 0.18)
	door.mesh = door_mesh
	door.position = Vector3(0.0, 1.3, 0.28)
	exit_material = StandardMaterial3D.new()
	exit_material.albedo_color = Color(0.55, 0.12, 0.08)
	exit_material.emission_enabled = true
	exit_material.emission = Color(0.35, 0.035, 0.02)
	door.material_override = exit_material
	frame.add_child(door)

	exit_area = Area3D.new()
	exit_area.name = "ExitTrigger"
	exit_area.position = Vector3(0.0, 1.0, -14.5)
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.8, 2.4, 2.0)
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
	hud.set("game_manager", self)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)


func _spawn_input_debug_overlay() -> void:
	var debug_layer := CanvasLayer.new()
	debug_layer.name = "InputDebugLayer"
	debug_layer.layer = 20
	add_child(debug_layer)

	var panel := PanelContainer.new()
	panel.name = "InputDebugPanel"
	panel.position = Vector2(14.0, 92.0)
	panel.custom_minimum_size = Vector2(280.0, 66.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.015, 0.025, 0.03, 0.88)
	panel_style.border_color = Color(0.32, 0.62, 0.68, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", panel_style)

	input_debug_label = Label.new()
	input_debug_label.name = "InputDebugText"
	input_debug_label.add_theme_font_size_override("font_size", 13)
	input_debug_label.add_theme_color_override("font_color", Color(0.86, 0.96, 0.94))
	input_debug_label.text = "KEY INPUT  W:--  A:--  S:--  D:--\\nMOVE VECTOR  X:+0.00  Y:+0.00"
	panel.add_child(input_debug_label)
	debug_layer.add_child(panel)

func _on_exit_body_entered(body: Node3D) -> void:
	if body != player or game_finished:
		return
	if remaining_infected <= 0:
		_finish_game(true)
	else:
		if is_instance_valid(hud):
			hud.call("set_objective", "Exit sealed — eliminate all infected first")

func on_infected_killed() -> void:
	remaining_infected = max(0, remaining_infected - 1)
	if remaining_infected == 0:
		exit_material.albedo_color = Color(0.12, 0.5, 0.24)
		exit_material.emission = Color(0.04, 0.25, 0.08)
	_update_hud()

func on_player_status_changed() -> void:
	_update_hud()

func on_player_died() -> void:
	_finish_game(false)

func _finish_game(victory: bool) -> void:
	if game_finished:
		return
	game_finished = true
	if is_instance_valid(player):
		player.set_physics_process(false)
		player.set_process(false)
	if is_instance_valid(hud):
		hud.call("show_end_screen", victory)

func _update_hud() -> void:
	if is_instance_valid(hud) and is_instance_valid(player):
		hud.call("set_status", int(player.get("health")), int(player.get("ammo")), int(player.get("reserve_ammo")), remaining_infected)
		if remaining_infected <= 0:
			hud.call("set_objective", "Objective: Reach the green exit")
		else:
			hud.call("set_objective", "Objective: Eliminate %d infected and reach the exit" % remaining_infected)
