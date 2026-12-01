extends Control

var status_label: Label
var chapter_label: Label
var control_hint_label: Label
var objective_label: Label
var interaction_label: Label
var end_label: Label
var feedback_label: Label
var joystick_touch: int = -1
var fire_touch: int = -1
var look_touch: int = -1
var last_look_position: Vector2 = Vector2.ZERO
var game_manager: Node
var joystick_vector: Vector2 = Vector2.ZERO
var ended: bool = false
var feedback_timer: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	chapter_label = _make_label(Vector2(24.0, 14.0), 15, Color(0.72, 0.77, 0.68))
	chapter_label.text = "QUARANTINE ZONE  /  ZERO WARD"
	add_child(chapter_label)

	# Desktop gets concise keyboard/mouse guidance; touch devices keep the
	# virtual joystick and action buttons instead.
	if not DisplayServer.is_touchscreen_available():
		control_hint_label = _make_label(Vector2.ZERO, 14, Color(0.78, 0.84, 0.80))
		control_hint_label.text = "WASD 移動  ·  右鍵拖曳視角  ·  左鍵／空白鍵／FIRE 按鈕射擊  ·  R 換彈  ·  E 互動"
		control_hint_label.anchor_left = 1.0
		control_hint_label.anchor_right = 1.0
		control_hint_label.offset_left = -650.0
		control_hint_label.offset_right = -20.0
		control_hint_label.offset_top = 15.0
		control_hint_label.offset_bottom = 40.0
		control_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(control_hint_label)

		var desktop_fire_button := Button.new()
		desktop_fire_button.name = "DesktopFireButton"
		desktop_fire_button.text = "開火  FIRE  [SPACE]"
		desktop_fire_button.tooltip_text = "點擊射擊，也可按空白鍵或滑鼠左鍵"
		desktop_fire_button.anchor_left = 1.0
		desktop_fire_button.anchor_top = 1.0
		desktop_fire_button.anchor_right = 1.0
		desktop_fire_button.anchor_bottom = 1.0
		desktop_fire_button.offset_left = -190.0
		desktop_fire_button.offset_top = -104.0
		desktop_fire_button.offset_right = -24.0
		desktop_fire_button.offset_bottom = -34.0
		desktop_fire_button.add_theme_font_size_override("font_size", 17)
		desktop_fire_button.focus_mode = Control.FOCUS_NONE
		desktop_fire_button.pressed.connect(_request_fire)
		add_child(desktop_fire_button)

	status_label = _make_label(Vector2(24.0, 37.0), 24, Color(0.94, 0.95, 0.88))
	add_child(status_label)

	objective_label = _make_label(Vector2(24.0, 75.0), 18, Color(0.78, 0.86, 0.82))
	objective_label.custom_minimum_size = Vector2(650.0, 28.0)
	add_child(objective_label)

	interaction_label = _make_label(Vector2(24.0, 111.0), 21, Color(1.0, 0.78, 0.38))
	interaction_label.custom_minimum_size = Vector2(600.0, 30.0)
	interaction_label.visible = false
	add_child(interaction_label)

	feedback_label = _make_label(Vector2(24.0, 148.0), 17, Color(1.0, 0.72, 0.46))
	feedback_label.custom_minimum_size = Vector2(620.0, 28.0)
	add_child(feedback_label)

	end_label = Label.new()
	end_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	end_label.position = Vector2(-280.0, -105.0)
	end_label.size = Vector2(560.0, 210.0)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	end_label.add_theme_font_size_override("font_size", 34)
	end_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.72))
	end_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	end_label.add_theme_constant_override("shadow_offset_x", 3)
	end_label.add_theme_constant_override("shadow_offset_y", 3)
	end_label.visible = false
	add_child(end_label)
	set_process(true)

func _make_label(position: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = position
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label

func _process(delta: float) -> void:
	_update_mobile_actions()
	if feedback_timer > 0.0:
		feedback_timer = maxf(0.0, feedback_timer - delta)
		if feedback_timer <= 0.0 and is_instance_valid(feedback_label):
			feedback_label.text = ""
	queue_redraw()

func _input(event: InputEvent) -> void:
	var viewport_size := get_viewport_rect().size
	var fire_center := Vector2(viewport_size.x - 105.0, viewport_size.y - 112.0)
	var reload_center := Vector2(viewport_size.x - 232.0, viewport_size.y - 91.0)
	var interact_center := Vector2(viewport_size.x - 359.0, viewport_size.y - 91.0)

	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < viewport_size.x * 0.43 and event.position.y > viewport_size.y * 0.38:
				joystick_touch = event.index
				_update_joystick(event.position, viewport_size)
			elif event.position.distance_to(fire_center) < 68.0:
				fire_touch = event.index
				if is_instance_valid(game_manager) and game_manager.has_method("request_player_fire"):
					game_manager.call("request_player_fire")
			elif event.position.distance_to(reload_center) < 49.0:
				if is_instance_valid(game_manager) and game_manager.has_method("request_player_reload"):
					game_manager.call("request_player_reload")
			elif event.position.distance_to(interact_center) < 51.0:
				if is_instance_valid(game_manager) and game_manager.has_method("request_interact"):
					game_manager.call("request_interact")
			elif event.position.x >= viewport_size.x * 0.46:
				look_touch = event.index
				last_look_position = event.position
		else:
			if event.index == joystick_touch:
				joystick_touch = -1
				joystick_vector = Vector2.ZERO
			if event.index == fire_touch:
				fire_touch = -1
			if event.index == look_touch:
				look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == joystick_touch:
			_update_joystick(event.position, viewport_size)
		elif event.index == look_touch and is_instance_valid(game_manager):
			var drag_delta: Vector2 = event.position - last_look_position
			game_manager.set("camera_yaw", wrapf(float(game_manager.get("camera_yaw")) - drag_delta.x * 0.006, -PI, PI))
			game_manager.set("camera_pitch", clampf(float(game_manager.get("camera_pitch")) - drag_delta.y * 0.003, -0.12, 0.22))
			last_look_position = event.position

func _request_fire() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("request_player_fire"):
		game_manager.call("request_player_fire")


func _update_joystick(position: Vector2, viewport_size: Vector2) -> void:
	var center := Vector2(128.0, viewport_size.y - 132.0)
	var offset := position - center
	joystick_vector = offset.limit_length(76.0) / 76.0

func _update_mobile_actions() -> void:
	_set_action("move_left", maxf(0.0, -joystick_vector.x))
	_set_action("move_right", maxf(0.0, joystick_vector.x))
	_set_action("move_forward", maxf(0.0, -joystick_vector.y))
	_set_action("move_back", maxf(0.0, joystick_vector.y))

func _set_action(action: String, strength: float) -> void:
	Input.action_release(action)
	if strength > 0.03:
		Input.action_press(action, strength)

func set_status(health: int, ammo: int, reserve: int, infected: int) -> void:
	if is_instance_valid(status_label):
		status_label.text = "HP %03d     SHELLS %02d / %02d     INFECTED %02d" % [health, ammo, reserve, infected]

func set_chapter(value: String) -> void:
	if is_instance_valid(chapter_label):
		chapter_label.text = value

func set_objective(value: String) -> void:
	if is_instance_valid(objective_label):
		objective_label.text = value

func set_interaction_prompt(value: String) -> void:
	if is_instance_valid(interaction_label):
		interaction_label.text = value
		interaction_label.visible = not value.is_empty()

func set_reload_feedback(value: String) -> void:
	if is_instance_valid(feedback_label):
		feedback_label.text = value
		feedback_timer = 2.5

func show_end_screen(victory: bool) -> void:
	ended = true
	if is_instance_valid(end_label):
		end_label.visible = true
		if victory:
			end_label.text = "AREA SECURED\n你成功逃離零號病房\n按 ENTER 重新開始"
		else:
			end_label.text = "YOU DIED\n封鎖區任務失敗\n按 ENTER 再試一次"

func _draw() -> void:
	var viewport_size := get_viewport_rect().size
	var joystick_center := Vector2(128.0, viewport_size.y - 132.0)
	var fire_center := Vector2(viewport_size.x - 105.0, viewport_size.y - 112.0)
	var reload_center := Vector2(viewport_size.x - 232.0, viewport_size.y - 91.0)
	var interact_center := Vector2(viewport_size.x - 359.0, viewport_size.y - 91.0)

	# Center reticle.
	var center := viewport_size * 0.5
	draw_arc(center, 10.0, 0.0, TAU, 24, Color(0.9, 0.92, 0.86, 0.82), 1.5)
	draw_line(center + Vector2(-17, 0), center + Vector2(-7, 0), Color(0.9, 0.92, 0.86, 0.82), 1.5)
	draw_line(center + Vector2(7, 0), center + Vector2(17, 0), Color(0.9, 0.92, 0.86, 0.82), 1.5)
	draw_line(center + Vector2(0, -17), center + Vector2(0, -7), Color(0.9, 0.92, 0.86, 0.82), 1.5)
	draw_line(center + Vector2(0, 7), center + Vector2(0, 17), Color(0.9, 0.92, 0.86, 0.82), 1.5)

	# Desktop players use keyboard and mouse; do not cover the scene with
	# touch-only controls on a non-touch display.
	if not DisplayServer.is_touchscreen_available():
		return

	# Virtual movement pad.
	draw_circle(joystick_center, 78.0, Color(0.05, 0.07, 0.07, 0.32))
	draw_arc(joystick_center, 78.0, 0.0, TAU, 48, Color(0.8, 0.86, 0.82, 0.48), 2.0)
	draw_circle(joystick_center + joystick_vector * 45.0, 32.0, Color(0.72, 0.79, 0.75, 0.42))

	# Fire, reload and interaction controls.
	draw_circle(fire_center, 62.0, Color(0.47, 0.12, 0.09, 0.62))
	draw_arc(fire_center, 62.0, 0.0, TAU, 48, Color(1.0, 0.78, 0.65, 0.86), 2.5)
	draw_string(ThemeDB.fallback_font, fire_center + Vector2(-24, 7), "FIRE", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)

	draw_circle(reload_center, 43.0, Color(0.10, 0.15, 0.16, 0.68))
	draw_arc(reload_center, 43.0, 0.0, TAU, 48, Color(0.75, 0.85, 0.82, 0.84), 2.0)
	draw_string(ThemeDB.fallback_font, reload_center + Vector2(-7, 7), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)

	draw_circle(interact_center, 43.0, Color(0.34, 0.27, 0.10, 0.72))
	draw_arc(interact_center, 43.0, 0.0, TAU, 48, Color(1.0, 0.82, 0.42, 0.9), 2.0)
	draw_string(ThemeDB.fallback_font, interact_center + Vector2(-17, 6), "USE", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
