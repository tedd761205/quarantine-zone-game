extends Control

var status_label: Label
var chapter_label: Label
var control_hint_label: Label
var objective_label: Label
var navigation_label: Label
var interaction_label: Label
var end_label: Label
var feedback_label: Label
var joystick_touch: int = -1
var fire_touch: int = -1
var crouch_touch: int = -1
var look_touch: int = -1
var last_look_position: Vector2 = Vector2.ZERO
var game_manager: Node
var joystick_vector: Vector2 = Vector2.ZERO
var ended: bool = false
var feedback_timer: float = 0.0
var hit_marker_timer: float = 0.0
var hit_marker_headshot: bool = false
var last_drawn_joystick_vector: Vector2 = Vector2.ZERO
var ui_font: FontFile
var backpack_panel: PanelContainer
var backpack_slots: Array[Button] = []
var pause_button: Button
var pause_overlay: ColorRect
var pause_title: Label
var pause_subtitle: Label
var pause_controls_label: Label
var pause_action_buttons: Array[Button] = []
var title_action_buttons: Array[Button] = []
var controls_back_button: Button
var difficulty_row: HBoxContainer
var difficulty_option: OptionButton
var camera_settings_panel: VBoxContainer
var camera_distance_slider: HSlider
var camera_turn_sensitivity_slider: HSlider
var camera_auto_smoothness_slider: HSlider
var camera_distance_value_label: Label
var camera_turn_sensitivity_value_label: Label
var camera_auto_smoothness_value_label: Label
var camera_settings_back_button: Button
var evidence_archive_button: Button
var evidence_archive_scroll: ScrollContainer
var evidence_archive_content: VBoxContainer
var evidence_archive_summary: Label
var evidence_archive_back_button: Button
var boss_panel: PanelContainer
var boss_name_label: Label
var boss_phase_label: Label
var boss_health_bar: ProgressBar
var boss_hint_label: Label
var chapter_two_button: Button
var chapter_three_button: Button
var chapter_four_button: Button
var chapter_five_button: Button
var chapter_next_button: Button
var campaign_menu_button: Button
var title_continue_button: Button
var title_restart_button: Button
var title_back_button: Button
var campaign_menu_is_postgame: bool = false
var investigation_mode_button: Button
var investigation_mode_selected: bool = false
var true_ending_overlay: ColorRect
var true_ending_header: Label
var true_ending_message: Label
var true_ending_counter: Label
var true_ending_continue_button: Button
var true_ending_skip_button: Button
var true_ending_step: int = 0
var true_ending_active: bool = false
var final_choice_overlay: ColorRect
var final_choice_status_label: Label
var final_choice_destroy_button: Button
var final_choice_takeover_button: Button
var branch_ending_overlay: ColorRect
var branch_ending_header: Label
var branch_ending_message: Label
var branch_ending_counter: Label
var branch_ending_continue_button: Button
var branch_ending_skip_button: Button
var branch_ending_scene_card: PanelContainer
var branch_ending_scene_status: Label
var branch_ending_scene_core: Label
var branch_ending_scene_footer: Label
var branch_ending_choice: String = ""
var branch_ending_step: int = 0
var branch_ending_active: bool = false
var branch_ending_return_to_archive: bool = false
var evidence_archive_replay_button: Button
var autopilot_button: Button
var autopilot_status_label: Label
var autopilot_log_button: Button
var autopilot_log_panel: PanelContainer
var autopilot_log_text_edit: TextEdit
var autopilot_log_refresh_timer: float = 0.0
var mission_panel: PanelContainer
var mission_rows: Array[Label] = []
var desktop_fire_button: Button
var backpack_button: Button
var desktop_shortcut_panel: PanelContainer
var touch_input_layout: bool = false
var responsive_scale: float = 1.0
var last_responsive_viewport_size: Vector2 = Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_ui_font()

	chapter_label = _make_label(Vector2(24.0, 14.0), 15, Color(0.72, 0.77, 0.68))
	chapter_label.name = "ChapterLabel"
	chapter_label.text = "QUARANTINE ZONE  /  ZERO WARD"
	chapter_label.visible = not DisplayServer.is_touchscreen_available()
	add_child(chapter_label)

	autopilot_button = Button.new()
	_apply_control_font(autopilot_button)
	autopilot_button.name = "AutopilotButton"
	autopilot_button.text = "AUTO DEMO"
	autopilot_button.tooltip_text = "Start automatic movement and combat on this scene"
	touch_input_layout = DisplayServer.is_touchscreen_available()
	var touch_layout := touch_input_layout
	if touch_layout:
		autopilot_button.anchor_left = 0.0
		autopilot_button.anchor_right = 0.0
		autopilot_button.offset_left = 12.0
		autopilot_button.offset_right = 212.0
		autopilot_button.offset_top = 14.0
		autopilot_button.offset_bottom = 62.0
	else:
		autopilot_button.anchor_left = 1.0
		autopilot_button.anchor_right = 1.0
		autopilot_button.offset_left = -380.0
		autopilot_button.offset_right = -170.0
		autopilot_button.offset_top = 96.0
		autopilot_button.offset_bottom = 144.0
	autopilot_button.add_theme_font_size_override("font_size", 15)
	autopilot_button.focus_mode = Control.FOCUS_NONE
	autopilot_button.mouse_filter = Control.MOUSE_FILTER_STOP
	autopilot_button.z_index = 80
	autopilot_button.pressed.connect(_toggle_autopilot)
	add_child(autopilot_button)

	autopilot_status_label = _make_label(Vector2.ZERO, 12, Color(0.55, 0.94, 0.78))
	autopilot_status_label.name = "AutopilotStatusLabel"
	autopilot_status_label.anchor_left = 1.0
	autopilot_status_label.anchor_right = 1.0
	if touch_layout:
		autopilot_status_label.offset_left = -340.0
		autopilot_status_label.offset_right = -18.0
		autopilot_status_label.offset_top = 66.0
		autopilot_status_label.offset_bottom = 88.0
	else:
		autopilot_status_label.offset_left = -430.0
		autopilot_status_label.offset_right = -170.0
		autopilot_status_label.offset_top = 148.0
		autopilot_status_label.offset_bottom = 170.0
	autopilot_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	autopilot_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	autopilot_status_label.z_index = 80
	autopilot_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	autopilot_status_label.visible = false
	autopilot_status_label.z_index = 20
	add_child(autopilot_status_label)
	_build_autopilot_log_panel(touch_layout)

	# Desktop shortcuts stay visible in a compact two-line card at the top-right.
	if not DisplayServer.is_touchscreen_available():
		_build_desktop_shortcuts()

		desktop_fire_button = Button.new()
		_apply_control_font(desktop_fire_button)
		desktop_fire_button.name = "DesktopFireButton"
		desktop_fire_button.text = "開火  FIRE  [LEFT CLICK]"
		desktop_fire_button.tooltip_text = "點擊射擊，也可按滑鼠左鍵；空白鍵跳躍"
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
		desktop_fire_button.mouse_filter = Control.MOUSE_FILTER_STOP
		desktop_fire_button.z_index = 100
		desktop_fire_button.pressed.connect(_request_fire)
		add_child(desktop_fire_button)

	status_label = _make_label(Vector2(24.0, 37.0), 24, Color(0.94, 0.95, 0.88))
	status_label.name = "StatusLabel"
	if DisplayServer.is_touchscreen_available():
		status_label.add_theme_font_size_override("font_size", 16)
	add_child(status_label)

	objective_label = _make_label(Vector2(24.0, 75.0), 18, Color(0.78, 0.86, 0.82))
	objective_label.name = "ObjectiveLabel"
	objective_label.custom_minimum_size = Vector2(650.0, 28.0)
	add_child(objective_label)

	navigation_label = _make_label(Vector2(24.0, 108.0), 17, Color(0.98, 0.80, 0.48))
	navigation_label.name = "NavigationLabel"
	navigation_label.name = "NavigationLabel"
	navigation_label.custom_minimum_size = Vector2(620.0, 26.0)
	add_child(navigation_label)

	interaction_label = _make_label(Vector2(24.0, 141.0), 20, Color(1.0, 0.78, 0.38))
	interaction_label.name = "InteractionLabel"
	interaction_label.custom_minimum_size = Vector2(600.0, 30.0)
	interaction_label.visible = false
	add_child(interaction_label)

	feedback_label = _make_label(Vector2(24.0, 178.0), 17, Color(1.0, 0.72, 0.46))
	feedback_label.name = "FeedbackLabel"
	feedback_label.custom_minimum_size = Vector2(620.0, 28.0)
	add_child(feedback_label)
	_build_boss_health_panel()
	_build_mission_tracker()

	end_label = Label.new()
	_apply_control_font(end_label)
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
	end_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(end_label)
	chapter_next_button = _make_pause_button("進入下一章  /  NEXT CHAPTER", _start_next_chapter)
	chapter_next_button.name = "ChapterNextButton"
	chapter_next_button.set_anchors_preset(Control.PRESET_CENTER)
	chapter_next_button.position = Vector2(-165.0, 116.0)
	chapter_next_button.custom_minimum_size = Vector2(330.0, 60.0)
	chapter_next_button.size = Vector2(330.0, 60.0)
	chapter_next_button.focus_mode = Control.FOCUS_ALL
	chapter_next_button.mouse_filter = Control.MOUSE_FILTER_STOP
	chapter_next_button.visible = false
	chapter_next_button.z_index = 120
	add_child(chapter_next_button)
	campaign_menu_button = _make_pause_button("章節選單  /  CAMPAIGN MENU", _show_completed_campaign_menu)
	campaign_menu_button.name = "CampaignMenuButton"
	campaign_menu_button.set_anchors_preset(Control.PRESET_CENTER)
	campaign_menu_button.position = Vector2(-165.0, 116.0)
	campaign_menu_button.custom_minimum_size = Vector2(330.0, 60.0)
	campaign_menu_button.size = Vector2(330.0, 60.0)
	campaign_menu_button.focus_mode = Control.FOCUS_ALL
	campaign_menu_button.mouse_filter = Control.MOUSE_FILTER_STOP
	campaign_menu_button.visible = false
	campaign_menu_button.z_index = 120
	add_child(campaign_menu_button)

	backpack_button = Button.new()
	_apply_control_font(backpack_button)
	backpack_button.name = "BackpackButton"
	backpack_button.text = "背包  TAB"
	backpack_button.anchor_left = 1.0
	backpack_button.anchor_right = 1.0
	backpack_button.offset_left = -154.0
	backpack_button.offset_right = -22.0
	backpack_button.offset_top = 96.0 if DisplayServer.is_touchscreen_available() else 48.0
	backpack_button.offset_bottom = 136.0 if DisplayServer.is_touchscreen_available() else 88.0
	backpack_button.focus_mode = Control.FOCUS_NONE
	backpack_button.pressed.connect(_toggle_backpack)
	add_child(backpack_button)

	pause_button = Button.new()
	_apply_control_font(pause_button)
	pause_button.name = "PauseButton"
	pause_button.text = "暫停  ESC"
	pause_button.anchor_left = 1.0
	pause_button.anchor_right = 1.0
	pause_button.offset_left = -154.0
	pause_button.offset_right = -22.0
	pause_button.offset_top = 144.0 if DisplayServer.is_touchscreen_available() else 96.0
	pause_button.offset_bottom = 184.0 if DisplayServer.is_touchscreen_available() else 136.0
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(_request_pause)
	add_child(pause_button)

	_build_backpack_panel()
	_build_pause_overlay()
	set_process(true)
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_apply_responsive_layout(true)

func _build_autopilot_log_panel(touch_layout: bool) -> void:
	autopilot_log_button = Button.new()
	_apply_control_font(autopilot_log_button)
	autopilot_log_button.name = "AutopilotLogButton"
	autopilot_log_button.text = "診斷紀錄"
	autopilot_log_button.tooltip_text = "查看自動演示的走動、避障、卡住與攻擊紀錄"
	if touch_layout:
		autopilot_log_button.anchor_left = 1.0
		autopilot_log_button.anchor_right = 1.0
		autopilot_log_button.offset_left = -112.0
		autopilot_log_button.offset_right = -12.0
		autopilot_log_button.offset_top = 14.0
		autopilot_log_button.offset_bottom = 62.0
	else:
		autopilot_log_button.anchor_left = 1.0
		autopilot_log_button.anchor_right = 1.0
		autopilot_log_button.offset_left = -160.0
		autopilot_log_button.offset_right = -22.0
		autopilot_log_button.offset_top = 144.0
		autopilot_log_button.offset_bottom = 184.0
	autopilot_log_button.add_theme_font_size_override("font_size", 13)
	autopilot_log_button.focus_mode = Control.FOCUS_NONE
	autopilot_log_button.z_index = 100
	autopilot_log_button.pressed.connect(_toggle_autopilot_log_panel)
	add_child(autopilot_log_button)

	autopilot_log_panel = PanelContainer.new()
	autopilot_log_panel.name = "AutopilotLogPanel"
	autopilot_log_panel.z_index = 160
	autopilot_log_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var viewport_size := get_viewport_rect().size
	autopilot_log_panel.position = Vector2(18.0, 205.0)
	autopilot_log_panel.size = Vector2(maxf(260.0, minf(620.0, viewport_size.x - 36.0)), maxf(180.0, minf(340.0, viewport_size.y - 225.0)))
	autopilot_log_panel.custom_minimum_size = Vector2(280.0, 180.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.045, 0.043, 0.96)
	panel_style.border_color = Color(0.35, 0.62, 0.52, 0.95)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 8.0
	panel_style.content_margin_right = 8.0
	panel_style.content_margin_top = 8.0
	panel_style.content_margin_bottom = 8.0
	autopilot_log_panel.add_theme_stylebox_override("panel", panel_style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	autopilot_log_panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title_label := Label.new()
	_apply_control_font(title_label)
	title_label.text = "自動演示診斷紀錄（時間／座標／路徑／攻擊）"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_size_override("font_size", 12)
	header.add_child(title_label)
	var copy_button := Button.new()
	_apply_control_font(copy_button)
	copy_button.name = "AutopilotLogCopyButton"
	copy_button.text = "複製"
	copy_button.focus_mode = Control.FOCUS_NONE
	copy_button.pressed.connect(_copy_autopilot_log)
	header.add_child(copy_button)
	var refresh_button := Button.new()
	_apply_control_font(refresh_button)
	refresh_button.name = "AutopilotLogRefreshButton"
	refresh_button.text = "更新"
	refresh_button.focus_mode = Control.FOCUS_NONE
	refresh_button.pressed.connect(_refresh_autopilot_log_panel)
	header.add_child(refresh_button)
	var close_button := Button.new()
	_apply_control_font(close_button)
	close_button.text = "關閉"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(func() -> void: autopilot_log_panel.visible = false)
	header.add_child(close_button)
	autopilot_log_text_edit = TextEdit.new()
	autopilot_log_text_edit.name = "AutopilotLogText"
	autopilot_log_text_edit.editable = false
	autopilot_log_text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	autopilot_log_text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	autopilot_log_text_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	autopilot_log_text_edit.custom_minimum_size = Vector2(260.0, 145.0)
	autopilot_log_text_edit.add_theme_font_size_override("font_size", 10)
	column.add_child(autopilot_log_text_edit)
	autopilot_log_panel.visible = false
	add_child(autopilot_log_panel)


func _toggle_autopilot_log_panel() -> void:
	if is_instance_valid(autopilot_log_panel):
		autopilot_log_panel.visible = not autopilot_log_panel.visible
		if autopilot_log_panel.visible and is_instance_valid(autopilot_log_text_edit):
			_refresh_autopilot_log_panel()
			autopilot_log_text_edit.grab_focus()
			_autoscroll_autopilot_log()


func _refresh_autopilot_log_panel() -> void:
	if not is_instance_valid(autopilot_log_text_edit):
		return
	if not is_instance_valid(game_manager) or not game_manager.has_method("get_autopilot_log_text"):
		autopilot_log_text_edit.text = "診斷系統尚未就緒，請重新載入遊戲。"
		return
	var trace_text := String(game_manager.call("get_autopilot_log_text"))
	if trace_text.is_empty():
		trace_text = "尚無紀錄。\n請按「AUTO DEMO」啟動自動演示；角色開始移動後，這裡會自動更新。"
	if autopilot_log_text_edit.text != trace_text:
		autopilot_log_text_edit.text = trace_text
		_autoscroll_autopilot_log()


func _copy_autopilot_log() -> void:
	if not is_instance_valid(game_manager) or not game_manager.has_method("get_autopilot_log_text"):
		return
	var trace_text := String(game_manager.call("get_autopilot_log_text"))
	if trace_text.is_empty():
		trace_text = "尚無自動演示紀錄，請先啟動自動演示。"
	DisplayServer.clipboard_set(trace_text)
	if is_instance_valid(autopilot_status_label):
		autopilot_status_label.text = "診斷紀錄已複製，可貼到對話中"
		autopilot_status_label.visible = true


func set_autopilot_log_text(value: String) -> void:
	# Do not rebuild the large TextEdit buffer while the panel is closed.
	# The latest bounded trace is copied into the view only when it is opened.
	if not is_instance_valid(autopilot_log_text_edit) or not autopilot_log_panel.visible:
		return
	autopilot_log_text_edit.text = value
	_autoscroll_autopilot_log()


func _autoscroll_autopilot_log() -> void:
	if not is_instance_valid(autopilot_log_text_edit):
		return
	var last_line := maxi(0, autopilot_log_text_edit.get_line_count() - 1)
	autopilot_log_text_edit.set_caret_line(last_line)


func _build_boss_health_panel() -> void:
	boss_panel = PanelContainer.new()
	boss_panel.name = "BossHealthPanel"
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_width := minf(360.0, maxf(260.0, get_viewport_rect().size.x - 40.0))
	var panel_top := 112.0
	boss_panel.position = Vector2(maxf(20.0, get_viewport_rect().size.x - panel_width - 20.0), panel_top)
	boss_panel.size = Vector2(panel_width, 96.0)
	boss_panel.custom_minimum_size = Vector2(panel_width, 96.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.035, 0.032, 0.88)
	panel_style.border_color = Color(0.82, 0.56, 0.22, 0.92)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 12.0
	panel_style.content_margin_right = 12.0
	panel_style.content_margin_top = 7.0
	panel_style.content_margin_bottom = 7.0
	boss_panel.add_theme_stylebox_override("panel", panel_style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	boss_panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	boss_name_label = Label.new()
	_apply_control_font(boss_name_label)
	boss_name_label.text = "BOSS  /  病房統領"
	boss_name_label.add_theme_font_size_override("font_size", 15)
	boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.52))
	boss_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(boss_name_label)
	boss_phase_label = Label.new()
	_apply_control_font(boss_phase_label)
	boss_phase_label.text = "第一階段"
	boss_phase_label.add_theme_font_size_override("font_size", 13)
	boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.60))
	header.add_child(boss_phase_label)
	boss_health_bar = ProgressBar.new()
	boss_health_bar.name = "BossHealthBar"
	boss_health_bar.min_value = 0.0
	boss_health_bar.max_value = 100.0
	boss_health_bar.value = 100.0
	boss_health_bar.show_percentage = false
	boss_health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_health_bar.custom_minimum_size = Vector2(220.0, 16.0)
	var bar_background := StyleBoxFlat.new()
	bar_background.bg_color = Color(0.16, 0.18, 0.17, 0.95)
	bar_background.set_corner_radius_all(4)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.78, 0.17, 0.11, 1.0)
	bar_fill.set_corner_radius_all(4)
	boss_health_bar.add_theme_stylebox_override("background", bar_background)
	boss_health_bar.add_theme_stylebox_override("fill", bar_fill)
	column.add_child(boss_health_bar)
	boss_hint_label = Label.new()
	_apply_control_font(boss_hint_label)
	boss_hint_label.name = "BossWeakpointHint"
	boss_hint_label.text = ""
	boss_hint_label.add_theme_font_size_override("font_size", 12)
	boss_hint_label.add_theme_color_override("font_color", Color(0.48, 0.96, 0.83))
	boss_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(boss_hint_label)
	boss_panel.visible = false
	add_child(boss_panel)

func _boss_phase_name(phase: int, omega_boss: bool = false) -> String:
	if omega_boss:
		match phase:
			2:
				return "第二階段・突進"
			3:
				return "最終階段・腐蝕狂暴"
			_:
				return "第一階段・腐蝕"
	match phase:
		2:
			return "第二階段・衝鋒"
		3:
			return "最終階段・狂暴"
		_:
			return "第一階段・震地"

func show_boss_health(boss_name: String, health: int, max_health: int, phase: int) -> void:
	if not is_instance_valid(boss_panel):
		return
	boss_panel.visible = true
	update_boss_health(boss_name, health, max_health, phase)

func update_boss_health(boss_name: String, health: int, max_health: int, phase: int) -> void:
	if is_instance_valid(boss_name_label):
		boss_name_label.text = "BOSS  /  " + boss_name
	var omega_boss := boss_name.contains("Ω")
	if is_instance_valid(boss_phase_label):
		boss_phase_label.text = _boss_phase_name(phase, omega_boss)
	if is_instance_valid(boss_hint_label):
		boss_hint_label.text = "弱點：胸前發光核心｜電磁步槍命中可造成雙倍傷害" if omega_boss else ""
		boss_hint_label.visible = omega_boss
	if is_instance_valid(boss_health_bar):
		boss_health_bar.max_value = maxf(1.0, float(max_health))
		boss_health_bar.value = clampf(float(health), 0.0, boss_health_bar.max_value)

func hide_boss_health() -> void:
	if is_instance_valid(boss_panel):
		boss_panel.visible = false

func _apply_ui_font() -> void:
	# Use a static Regular font and assign it directly to each text control.
	# Control-level theme overrides do not reliably reach every nested widget.
	ui_font = load("res://assets/fonts/NotoSansTC-Regular.ttf") as FontFile
	if ui_font == null:
		push_warning("Traditional Chinese UI font is missing; using engine fallback")
		return
	add_theme_font_override("font", ui_font)

func _apply_control_font(control: Control) -> void:
	if is_instance_valid(control) and is_instance_valid(ui_font):
		control.add_theme_font_override("font", ui_font)

func _build_mission_tracker() -> void:
	if DisplayServer.is_touchscreen_available():
		return
	var viewport_width := get_viewport_rect().size.x
	var panel_width := minf(310.0, maxf(250.0, viewport_width - 40.0))
	mission_panel = PanelContainer.new()
	mission_panel.name = "MissionTracker"
	mission_panel.position = Vector2(22.0, 214.0)
	mission_panel.size = Vector2(panel_width, 168.0)
	mission_panel.custom_minimum_size = Vector2(panel_width, 168.0)
	mission_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.018, 0.035, 0.032, 0.88)
	panel_style.border_color = Color(0.50, 0.72, 0.57, 0.78)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 12.0
	panel_style.content_margin_right = 12.0
	panel_style.content_margin_top = 8.0
	panel_style.content_margin_bottom = 7.0
	mission_panel.add_theme_stylebox_override("panel", panel_style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	mission_panel.add_child(column)
	var heading := Label.new()
	_apply_control_font(heading)
	heading.text = "本章任務  /  MISSION ROUTE"
	heading.add_theme_font_size_override("font_size", 13)
	heading.add_theme_color_override("font_color", Color(0.94, 0.80, 0.48))
	column.add_child(heading)
	for index in range(5):
		var row := Label.new()
		_apply_control_font(row)
		row.name = "MissionStep%d" % index
		row.add_theme_font_size_override("font_size", 13)
		row.custom_minimum_size = Vector2(panel_width - 24.0, 23.0)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		mission_rows.append(row)
	add_child(mission_panel)

func set_mission_progress(chapter: int, has_access_card: bool, has_fuse: bool, generator_active: bool, remaining_infected: int, finished: bool) -> void:
	if mission_rows.size() != 5:
		return
	var steps: Array[String]
	match chapter:
		1:
			steps = [
				"左側 TRIAGE：取得安全卡",
				"右側 RECORDS：取回備用保險絲",
				"左側 GENERATOR：安裝保險絲",
				"清除隔離病房所有感染者",
				"走廊盡頭：進入撤離區"
			]
		2:
			steps = [
				"左側 SECURITY：取得通行晶片",
				"右側 CRYO：取回冷卻模組",
				"左側 PURGE：啟動淨化核心",
				"擊敗實驗體 Ω 與所有感染者",
				"走廊盡頭：離開地下研究所"
			]
		3:
			steps = [
				"左側 STAFF CONTROL：取得站務鑰匙",
				"右側 PLATFORM：取回牽引電源",
				"左側 SIGNAL CONTROL：解除軌道封鎖",
				"擊敗地鐵站暴君與月台感染者",
				"走廊盡頭：前往地表出口"
			]
		4:
			steps = [
				"左側 COMMAND：取得撤離授權卡",
				"右側 FUEL DEPOT：取回裝甲車電池",
				"左側 EVAC GATE：啟動撤離閘門",
				"擊敗地表變異體與封鎖線感染者",
				"走廊盡頭：進入最終撤離區"
			]
		_:
			steps = [
				"左側 IDENTITY CONTROL：取得身分金鑰",
				"右側 SPECIMEN VAULT：取回電源核心",
				"左側 POWER RELAY：啟動 ARCHIVIST 主控台",
				"擊敗 ARCHIVIST 核心守衛與哨兵",
				"深層核心室：取得最終封存紀錄"
			]
	var completed: Array[bool] = [
		has_access_card,
		has_fuse or generator_active,
		generator_active,
		remaining_infected <= 0,
		finished
	]
	var active_index := -1
	for index in range(completed.size()):
		if not completed[index]:
			active_index = index
			break
	for index in range(mission_rows.size()):
		var row := mission_rows[index]
		if completed[index]:
			row.text = "✓  " + steps[index]
			row.add_theme_color_override("font_color", Color(0.57, 0.82, 0.65))
		elif index == active_index:
			row.text = "▶  " + steps[index]
			row.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56))
		else:
			row.text = "○  " + steps[index]
			row.add_theme_color_override("font_color", Color(0.68, 0.75, 0.70))
	if is_instance_valid(mission_panel):
		mission_panel.visible = not ended
func _build_desktop_shortcuts() -> void:
	var panel := PanelContainer.new()
	desktop_shortcut_panel = panel
	panel.name = "DesktopShortcutPanel"
	var viewport_width := get_viewport_rect().size.x
	if viewport_width < 980.0:
		panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		panel.offset_left = 20.0
		panel.offset_right = maxf(20.0, viewport_width - 20.0)
		panel.offset_top = 184.0
		panel.offset_bottom = 258.0
	else:
		panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		panel.offset_left = -430.0
		panel.offset_right = -20.0
		panel.offset_top = 14.0
		panel.offset_bottom = 88.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.045, 0.042, 0.84)
	panel_style.border_color = Color(0.48, 0.53, 0.43, 0.72)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(9)
	panel_style.content_margin_left = 12.0
	panel_style.content_margin_right = 12.0
	panel_style.content_margin_top = 7.0
	panel_style.content_margin_bottom = 7.0
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	var heading := _make_label(Vector2.ZERO, 11, Color(0.78, 0.68, 0.43))
	heading.text = "操作提示  /  QUICK CONTROLS"
	column.add_child(heading)
	control_hint_label = _make_label(Vector2.ZERO, 12, Color(0.86, 0.90, 0.84))
	control_hint_label.text = "WASD 移動  ·  Shift 跑步  ·  Ctrl 蹲下  ·  Space 跳躍/攀爬  ·  Alt 閃避"
	column.add_child(control_hint_label)
	var second_row := _make_label(Vector2.ZERO, 12, Color(0.86, 0.90, 0.84))
	second_row.text = "JUMP 跳躍/攀爬  ·  DODGE 閃避  ·  CROUCH 蹲姿  ·  滑鼠開火/轉視角"
	column.add_child(second_row)

func _toggle_backpack() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("toggle_backpack"):
		game_manager.call("toggle_backpack")

func _build_backpack_panel() -> void:
	backpack_panel = PanelContainer.new()
	backpack_panel.name = "BackpackPanel"
	backpack_panel.set_anchors_preset(Control.PRESET_CENTER)
	backpack_panel.position = Vector2(-180.0, -215.0)
	backpack_panel.size = Vector2(360.0, 430.0)
	backpack_panel.custom_minimum_size = Vector2(360.0, 430.0)
	backpack_panel.visible = false
	backpack_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.055, 0.052, 0.96)
	panel_style.border_color = Color(0.62, 0.52, 0.30, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 18.0
	panel_style.content_margin_right = 18.0
	panel_style.content_margin_top = 14.0
	panel_style.content_margin_bottom = 14.0
	backpack_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(backpack_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	backpack_panel.add_child(column)
	var heading := Label.new()
	_apply_control_font(heading)
	heading.text = "生存者背包  /  FIELD PACK"
	heading.add_theme_font_size_override("font_size", 22)
	heading.add_theme_color_override("font_color", Color(0.91, 0.82, 0.59))
	column.add_child(heading)
	var summary := Label.new()
	_apply_control_font(summary)
	summary.name = "BackpackSummary"
	summary.text = "容量 0 / 12    ·    H 使用醫療包"
	summary.add_theme_font_size_override("font_size", 14)
	summary.add_theme_color_override("font_color", Color(0.76, 0.82, 0.75))
	column.add_child(summary)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	for index in range(12):
		var slot := Button.new()
		_apply_control_font(slot)
		slot.custom_minimum_size = Vector2(96.0, 66.0)
		slot.focus_mode = Control.FOCUS_NONE
		slot.add_theme_font_size_override("font_size", 12)
		if index == 0:
			slot.text = "醫療包 ×0\n點擊使用 [H]"
			slot.pressed.connect(_use_medkit)
		elif index == 1:
			slot.text = "散彈槍\n06 / 24"
			slot.pressed.connect(_select_shotgun)
		elif index == 2:
			slot.text = "手槍\n12 / 48"
			slot.pressed.connect(_select_pistol)
		elif index == 3:
			slot.text = "小刀\n近距離揮砍"
			slot.pressed.connect(_select_knife)
		elif index == 4:
			slot.text = "門禁卡\n尚未取得"
		elif index == 5:
			slot.text = "備用保險絲\n無"
		elif index == 6:
			slot.text = "電磁步槍\n尚未取得"
			slot.pressed.connect(_select_pulse_rifle)
		elif index == 7:
			slot.text = "防腐蝕模組\n尚未取得"
			slot.disabled = true
		else:
			slot.text = "空置\n—"
		grid.add_child(slot)
		backpack_slots.append(slot)
	var footer := Label.new()
	_apply_control_font(footer)
	footer.text = "點擊醫療包使用  ·  TAB 關閉"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_color_override("font_color", Color(0.69, 0.74, 0.68))
	column.add_child(footer)


func _build_pause_overlay() -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.name = "PauseMenuOverlay"
	pause_overlay.color = Color(0.008, 0.014, 0.016, 0.86)
	pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_overlay.visible = false
	pause_overlay.z_index = 50
	add_child(pause_overlay)

	var panel := PanelContainer.new()
	panel.name = "PauseMenuPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	var panel_width := minf(440.0, maxf(300.0, get_viewport_rect().size.x - 28.0))
	panel.position = Vector2(-panel_width * 0.5, -300.0)
	panel.size = Vector2(panel_width, 600.0)
	panel.custom_minimum_size = Vector2(panel_width, 600.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.055, 0.052, 0.99)
	panel_style.border_color = Color(0.68, 0.56, 0.32, 0.96)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 20.0
	panel_style.content_margin_right = 20.0
	panel_style.content_margin_top = 20.0
	panel_style.content_margin_bottom = 20.0
	panel.add_theme_stylebox_override("panel", panel_style)
	pause_overlay.add_child(panel)

	var column := VBoxContainer.new()
	column.name = "PauseMenuContent"
	column.add_theme_constant_override("separation", 11)
	panel.add_child(column)

	pause_title = _make_label(Vector2.ZERO, 27, Color(0.94, 0.84, 0.62))
	pause_title.name = "PauseMenuTitle"
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.text = "遊戲暫停"
	column.add_child(pause_title)

	pause_subtitle = _make_label(Vector2.ZERO, 12, Color(0.64, 0.73, 0.68))
	pause_subtitle.name = "PauseMenuSubtitle"
	pause_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_subtitle.text = "PAUSED  /  ZERO WARD"
	column.add_child(pause_subtitle)

	var divider_line := ColorRect.new()
	divider_line.color = Color(0.52, 0.44, 0.27, 0.8)
	divider_line.custom_minimum_size = Vector2(0.0, 1.0)
	column.add_child(divider_line)

	difficulty_row = HBoxContainer.new()
	difficulty_row.name = "DifficultyRow"
	difficulty_row.custom_minimum_size = Vector2(0.0, 40.0)
	difficulty_row.add_theme_constant_override("separation", 12)
	var difficulty_caption := _make_label(Vector2.ZERO, 15, Color(0.94, 0.84, 0.62))
	difficulty_caption.text = "戰鬥難度"
	difficulty_caption.custom_minimum_size = Vector2(92.0, 36.0)
	difficulty_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	difficulty_row.add_child(difficulty_caption)
	difficulty_option = OptionButton.new()
	_apply_control_font(difficulty_option)
	difficulty_option.name = "DifficultyOption"
	difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	difficulty_option.custom_minimum_size = Vector2(0.0, 38.0)
	difficulty_option.add_theme_font_size_override("font_size", 15)
	difficulty_option.focus_mode = Control.FOCUS_NONE
	difficulty_option.add_item("普通")
	difficulty_option.add_item("困難")
	difficulty_option.add_item("生存")
	var difficulty_popup := difficulty_option.get_popup()
	if is_instance_valid(difficulty_popup) and is_instance_valid(ui_font):
		difficulty_popup.add_theme_font_override("font", ui_font)
		difficulty_popup.add_theme_font_size_override("font_size", 15)
	difficulty_option.tooltip_text = "普通：標準強度；困難：敵人更快、更耐打；生存：高壓挑戰"
	difficulty_option.item_selected.connect(_on_difficulty_option_selected)
	difficulty_row.add_child(difficulty_option)
	column.add_child(difficulty_row)

	var camera_settings_button := _make_pause_button("防暈模式設定  /  CAMERA COMFORT", _show_camera_settings)
	camera_settings_button.name = "CameraSettingsButton"
	column.add_child(camera_settings_button)
	pause_action_buttons.append(camera_settings_button)

	evidence_archive_button = _make_pause_button("機密檔案冊  /  EVIDENCE ARCHIVE", _show_evidence_archive)
	evidence_archive_button.name = "EvidenceArchiveButton"
	column.add_child(evidence_archive_button)
	pause_action_buttons.append(evidence_archive_button)
	_build_camera_comfort_settings_panel(column)

	var continue_button := _make_pause_button("繼續遊戲  /  RESUME", _resume_game)
	continue_button.name = "ResumeButton"
	column.add_child(continue_button)
	pause_action_buttons.append(continue_button)

	var restart_button := _make_pause_button("重新開始本章  /  RESTART", _restart_chapter)
	column.add_child(restart_button)
	pause_action_buttons.append(restart_button)

	var controls_button := _make_pause_button("操作說明  /  CONTROLS", _show_pause_controls)
	column.add_child(controls_button)
	pause_action_buttons.append(controls_button)

	var title_button := _make_pause_button("返回標題畫面  /  TITLE", _show_title_screen)
	column.add_child(title_button)
	pause_action_buttons.append(title_button)

	pause_controls_label = _make_label(Vector2.ZERO, 15, Color(0.84, 0.89, 0.82))
	pause_controls_label.name = "PauseControlsText"
	pause_controls_label.text = "WASD：移動　Shift：奔跑\n導航箭頭 ←／→：按 A／D 側移穿過房門\n滑鼠右鍵拖曳：轉動視角\n滑鼠左鍵／Space：射擊\nR：裝填　E：互動\n小刀：靠近感染者後按開火揮砍\n1／2／3：選武器　Q：循環切換\nTab：背包　H：使用醫療包\nEsc／P：暫停或繼續"
	pause_controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	pause_controls_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pause_controls_label.custom_minimum_size = Vector2(0.0, 190.0)
	pause_controls_label.visible = false
	column.add_child(pause_controls_label)

	controls_back_button = _make_pause_button("返回暫停選單  /  BACK", _show_pause_menu)
	controls_back_button.visible = false
	column.add_child(controls_back_button)

	evidence_archive_scroll = ScrollContainer.new()
	evidence_archive_scroll.name = "EvidenceArchiveScroll"
	evidence_archive_scroll.custom_minimum_size = Vector2(0.0, 300.0)
	evidence_archive_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	evidence_archive_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	evidence_archive_scroll.visible = false
	column.add_child(evidence_archive_scroll)

	evidence_archive_content = VBoxContainer.new()
	evidence_archive_content.name = "EvidenceArchiveContent"
	evidence_archive_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	evidence_archive_content.add_theme_constant_override("separation", 9)
	evidence_archive_scroll.add_child(evidence_archive_content)

	evidence_archive_summary = _make_label(Vector2.ZERO, 14, Color(0.94, 0.82, 0.56))
	evidence_archive_summary.name = "EvidenceArchiveSummary"
	evidence_archive_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	evidence_archive_summary.custom_minimum_size = Vector2(0.0, 28.0)
	evidence_archive_content.add_child(evidence_archive_summary)

	evidence_archive_back_button = _make_pause_button("返回上一頁  /  BACK", _show_evidence_archive_back)
	evidence_archive_back_button.name = "EvidenceArchiveBackButton"
	evidence_archive_back_button.visible = false
	column.add_child(evidence_archive_back_button)

	title_continue_button = _make_pause_button("繼續遊戲  /  CONTINUE", _on_title_continue_pressed)
	title_continue_button.name = "TitleContinueButton"
	title_continue_button.visible = false
	column.add_child(title_continue_button)
	title_action_buttons.append(title_continue_button)

	title_restart_button = _make_pause_button("重新開始本章  /  RESTART", _on_title_restart_pressed)
	title_restart_button.name = "TitleRestartButton"
	title_restart_button.visible = false
	column.add_child(title_restart_button)
	title_action_buttons.append(title_restart_button)

	investigation_mode_button = _make_pause_button("線索回訪模式：關閉  /  INVESTIGATION OFF", _toggle_postgame_investigation_mode)
	investigation_mode_button.name = "InvestigationModeButton"
	investigation_mode_button.visible = false
	investigation_mode_button.custom_minimum_size = Vector2(0.0, 42.0)
	investigation_mode_button.add_theme_font_size_override("font_size", 14)
	column.add_child(investigation_mode_button)
	title_action_buttons.append(investigation_mode_button)

	chapter_two_button = _make_pause_button("進入第二章  /  UNDERGROUND LAB", _start_chapter_two)
	chapter_two_button.name = "ChapterTwoButton"
	chapter_two_button.visible = false
	column.add_child(chapter_two_button)
	title_action_buttons.append(chapter_two_button)

	chapter_three_button = _make_pause_button("進入第三章  /  TRANSIT HUB", _start_chapter_three)
	chapter_three_button.name = "ChapterThreeButton"
	chapter_three_button.visible = false
	column.add_child(chapter_three_button)
	title_action_buttons.append(chapter_three_button)

	chapter_four_button = _make_pause_button("進入第四章  /  SURFACE EVACUATION", _start_chapter_four)
	chapter_four_button.name = "ChapterFourButton"
	chapter_four_button.visible = false
	column.add_child(chapter_four_button)
	title_action_buttons.append(chapter_four_button)

	chapter_five_button = _make_pause_button("秘密章節  /  DIRECTOR BLACK SITE", _start_chapter_five)
	chapter_five_button.name = "ChapterFiveButton"
	chapter_five_button.visible = false
	chapter_five_button.add_theme_color_override("font_color", Color(0.82, 0.76, 1.0))
	column.add_child(chapter_five_button)
	title_action_buttons.append(chapter_five_button)

	title_back_button = _make_pause_button("返回暫停選單  /  BACK", _show_pause_menu)
	title_back_button.name = "TitleBackButton"
	title_back_button.visible = false
	column.add_child(title_back_button)
	title_action_buttons.append(title_back_button)

func _build_camera_comfort_settings_panel(parent_column: VBoxContainer) -> void:
	camera_settings_panel = VBoxContainer.new()
	camera_settings_panel.name = "CameraComfortSettingsPanel"
	camera_settings_panel.add_theme_constant_override("separation", 8)
	camera_settings_panel.visible = false
	parent_column.add_child(camera_settings_panel)

	var intro := _make_label(Vector2.ZERO, 13, Color(0.76, 0.84, 0.77))
	intro.text = "調整鏡頭距離與轉向速度，設定會自動儲存。"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	camera_settings_panel.add_child(intro)

	var distance_row := HBoxContainer.new()
	distance_row.name = "CameraDistanceRow"
	distance_row.add_theme_constant_override("separation", 8)
	var distance_caption := _make_label(Vector2.ZERO, 14, Color(0.94, 0.84, 0.62))
	distance_caption.text = "鏡頭距離"
	distance_caption.custom_minimum_size = Vector2(82.0, 34.0)
	distance_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	distance_row.add_child(distance_caption)
	camera_distance_slider = HSlider.new()
	camera_distance_slider.name = "CameraDistanceSlider"
	camera_distance_slider.min_value = 5.5
	camera_distance_slider.max_value = 9.0
	camera_distance_slider.step = 0.05
	camera_distance_slider.value = 6.65
	camera_distance_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_distance_slider.custom_minimum_size = Vector2(90.0, 34.0)
	camera_distance_slider.focus_mode = Control.FOCUS_NONE
	camera_distance_slider.value_changed.connect(_on_camera_distance_changed)
	distance_row.add_child(camera_distance_slider)
	camera_distance_value_label = _make_label(Vector2.ZERO, 13, Color(0.83, 0.90, 0.82))
	camera_distance_value_label.name = "CameraDistanceValue"
	camera_distance_value_label.custom_minimum_size = Vector2(48.0, 34.0)
	camera_distance_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	camera_distance_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	distance_row.add_child(camera_distance_value_label)
	camera_settings_panel.add_child(distance_row)

	var sensitivity_row := HBoxContainer.new()
	sensitivity_row.name = "CameraSensitivityRow"
	sensitivity_row.add_theme_constant_override("separation", 8)
	var sensitivity_caption := _make_label(Vector2.ZERO, 14, Color(0.94, 0.84, 0.62))
	sensitivity_caption.text = "轉向速度"
	sensitivity_caption.custom_minimum_size = Vector2(82.0, 34.0)
	sensitivity_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sensitivity_row.add_child(sensitivity_caption)
	camera_turn_sensitivity_slider = HSlider.new()
	camera_turn_sensitivity_slider.name = "CameraSensitivitySlider"
	camera_turn_sensitivity_slider.min_value = 0.50
	camera_turn_sensitivity_slider.max_value = 1.50
	camera_turn_sensitivity_slider.step = 0.05
	camera_turn_sensitivity_slider.value = 1.0
	camera_turn_sensitivity_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_turn_sensitivity_slider.custom_minimum_size = Vector2(90.0, 34.0)
	camera_turn_sensitivity_slider.focus_mode = Control.FOCUS_NONE
	camera_turn_sensitivity_slider.value_changed.connect(_on_camera_turn_sensitivity_changed)
	sensitivity_row.add_child(camera_turn_sensitivity_slider)
	camera_turn_sensitivity_value_label = _make_label(Vector2.ZERO, 13, Color(0.83, 0.90, 0.82))
	camera_turn_sensitivity_value_label.name = "CameraSensitivityValue"
	camera_turn_sensitivity_value_label.custom_minimum_size = Vector2(48.0, 34.0)
	camera_turn_sensitivity_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	camera_turn_sensitivity_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sensitivity_row.add_child(camera_turn_sensitivity_value_label)
	camera_settings_panel.add_child(sensitivity_row)

	var auto_row := HBoxContainer.new()
	auto_row.name = "CameraAutoSmoothnessRow"
	auto_row.add_theme_constant_override("separation", 8)
	var auto_caption := _make_label(Vector2.ZERO, 13, Color(0.94, 0.84, 0.62))
	auto_caption.text = "自動鎖定"
	auto_caption.custom_minimum_size = Vector2(82.0, 34.0)
	auto_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	auto_row.add_child(auto_caption)
	camera_auto_smoothness_slider = HSlider.new()
	camera_auto_smoothness_slider.name = "CameraAutoSmoothnessSlider"
	camera_auto_smoothness_slider.min_value = 0.0
	camera_auto_smoothness_slider.max_value = 1.0
	camera_auto_smoothness_slider.step = 0.05
	camera_auto_smoothness_slider.value = 0.70
	camera_auto_smoothness_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_auto_smoothness_slider.custom_minimum_size = Vector2(90.0, 34.0)
	camera_auto_smoothness_slider.focus_mode = Control.FOCUS_NONE
	camera_auto_smoothness_slider.value_changed.connect(_on_camera_auto_smoothness_changed)
	auto_row.add_child(camera_auto_smoothness_slider)
	camera_auto_smoothness_value_label = _make_label(Vector2.ZERO, 13, Color(0.83, 0.90, 0.82))
	camera_auto_smoothness_value_label.name = "CameraAutoSmoothnessValue"
	camera_auto_smoothness_value_label.custom_minimum_size = Vector2(48.0, 34.0)
	camera_auto_smoothness_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	camera_auto_smoothness_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	auto_row.add_child(camera_auto_smoothness_value_label)
	camera_settings_panel.add_child(auto_row)

	var auto_description := _make_label(Vector2.ZERO, 11, Color(0.64, 0.75, 0.68))
	auto_description.text = "只影響 AUTO DEMO 的目標鎖定鏡頭；越高轉向越平滑，手動視角不受影響。"
	auto_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	camera_settings_panel.add_child(auto_description)

	var reset_button := _make_pause_button("恢復建議設定  /  RESET", _reset_camera_settings)
	reset_button.name = "CameraSettingsResetButton"
	reset_button.custom_minimum_size = Vector2(0.0, 40.0)
	camera_settings_panel.add_child(reset_button)

	camera_settings_back_button = _make_pause_button("返回暫停選單  /  BACK", _show_pause_menu)
	camera_settings_back_button.name = "CameraSettingsBackButton"
	camera_settings_back_button.custom_minimum_size = Vector2(0.0, 44.0)
	camera_settings_panel.add_child(camera_settings_back_button)

	_refresh_camera_settings_controls()


func _refresh_camera_settings_controls() -> void:
	var distance := 6.65
	var sensitivity := 1.0
	var smoothness := 0.70
	if is_instance_valid(game_manager):
		distance = float(game_manager.get("camera_comfort_distance"))
		sensitivity = float(game_manager.get("camera_turn_sensitivity"))
		smoothness = float(game_manager.get("camera_auto_turn_smoothness"))
	if is_instance_valid(camera_distance_slider):
		camera_distance_slider.set_value_no_signal(distance)
	if is_instance_valid(camera_distance_value_label):
		camera_distance_value_label.text = "%.2f m" % distance
	if is_instance_valid(camera_turn_sensitivity_slider):
		camera_turn_sensitivity_slider.set_value_no_signal(sensitivity)
	if is_instance_valid(camera_turn_sensitivity_value_label):
		camera_turn_sensitivity_value_label.text = "%d%%" % roundi(sensitivity * 100.0)
	if is_instance_valid(camera_auto_smoothness_slider):
		camera_auto_smoothness_slider.set_value_no_signal(smoothness)
	if is_instance_valid(camera_auto_smoothness_value_label):
		camera_auto_smoothness_value_label.text = "%d%%" % roundi(smoothness * 100.0)


func _on_camera_distance_changed(value: float) -> void:
	if is_instance_valid(camera_distance_value_label):
		camera_distance_value_label.text = "%.2f m" % value
	if is_instance_valid(game_manager) and game_manager.has_method("set_camera_comfort_distance"):
		game_manager.call("set_camera_comfort_distance", value)


func _on_camera_turn_sensitivity_changed(value: float) -> void:
	if is_instance_valid(camera_turn_sensitivity_value_label):
		camera_turn_sensitivity_value_label.text = "%d%%" % roundi(value * 100.0)
	if is_instance_valid(game_manager) and game_manager.has_method("set_camera_turn_sensitivity"):
		game_manager.call("set_camera_turn_sensitivity", value)


func _on_camera_auto_smoothness_changed(value: float) -> void:
	if is_instance_valid(camera_auto_smoothness_value_label):
		camera_auto_smoothness_value_label.text = "%d%%" % roundi(value * 100.0)
	if is_instance_valid(game_manager) and game_manager.has_method("set_camera_auto_turn_smoothness"):
		game_manager.call("set_camera_auto_turn_smoothness", value)


func _reset_camera_settings() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("reset_camera_comfort_settings"):
		game_manager.call("reset_camera_comfort_settings")
	_refresh_camera_settings_controls()


func _make_pause_button(button_text: String, callback: Callable) -> Button:
	var button := Button.new()
	_apply_control_font(button)
	button.text = button_text
	button.custom_minimum_size = Vector2(0.0, 48.0)
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color(0.92, 0.93, 0.86))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.88, 0.58))
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button

func _on_difficulty_option_selected(index: int) -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("set_difficulty"):
		game_manager.call("set_difficulty", index)

func set_difficulty_selection(index: int) -> void:
	if is_instance_valid(difficulty_option):
		difficulty_option.select(clampi(index, 0, 2))

func _toggle_autopilot() -> void:
	if not is_instance_valid(game_manager) or not game_manager.has_method("toggle_autopilot"):
		set_autopilot_state(false, "AUTO DEMO: CONTROLLER NOT READY")
		return
	var was_enabled := bool(game_manager.get("autopilot_enabled"))
	if is_instance_valid(autopilot_button):
		autopilot_button.disabled = true
	if is_instance_valid(autopilot_status_label):
		autopilot_status_label.text = "AUTO DEMO: STOPPING" if was_enabled else "AUTO DEMO: STARTING"
		autopilot_status_label.visible = true
	game_manager.call("toggle_autopilot")
	if is_instance_valid(autopilot_button):
		autopilot_button.disabled = false

func set_autopilot_state(enabled: bool, _status_text: String = "") -> void:
	if is_instance_valid(autopilot_log_button):
		autopilot_log_button.visible = true
	if is_instance_valid(autopilot_button):
		autopilot_button.text = "STOP AUTO" if enabled else "AUTO DEMO"
		autopilot_button.tooltip_text = "Stop automatic control" if enabled else "Start automatic movement and combat"
	if is_instance_valid(autopilot_status_label):
		autopilot_status_label.text = "AUTO DEMO: RUNNING" if enabled else "AUTO DEMO: STOPPED"
		autopilot_status_label.visible = true

func _request_pause() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("toggle_pause"):
		game_manager.call("toggle_pause")

func _resume_game() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("set_game_paused"):
		game_manager.call("set_game_paused", false)

func _restart_chapter() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("restart_chapter"):
		game_manager.call("restart_chapter")

func _set_pause_page(title_text: String, subtitle_text: String, show_pause_actions: bool, show_title_actions: bool, show_controls: bool, show_camera_settings: bool = false, show_evidence_archive: bool = false) -> void:
	if is_instance_valid(pause_title):
		pause_title.text = title_text
	if is_instance_valid(pause_subtitle):
		pause_subtitle.text = subtitle_text
	for button in pause_action_buttons:
		button.visible = show_pause_actions
	for button in title_action_buttons:
		button.visible = show_title_actions
	if is_instance_valid(pause_controls_label):
		pause_controls_label.visible = show_controls
	if is_instance_valid(controls_back_button):
		controls_back_button.visible = show_controls
	if is_instance_valid(camera_settings_panel):
		camera_settings_panel.visible = show_camera_settings
	if is_instance_valid(evidence_archive_scroll):
		evidence_archive_scroll.visible = show_evidence_archive
	if is_instance_valid(evidence_archive_back_button):
		evidence_archive_back_button.visible = show_evidence_archive
	if show_evidence_archive:
		_refresh_evidence_archive()
	if is_instance_valid(difficulty_row):
		difficulty_row.visible = show_pause_actions or show_title_actions

func _show_pause_menu() -> void:
	_set_pause_page("遊戲暫停", "PAUSED  /  ZERO WARD", true, false, false)

func _show_pause_controls() -> void:
	_set_pause_page("操作說明", "HOW TO SURVIVE", false, false, true)

func _show_evidence_archive() -> void:
	if is_instance_valid(pause_overlay):
		pause_overlay.visible = true
	_set_pause_page("機密檔案冊", "EVIDENCE ARCHIVE  /  RECOVERED RECORDS", false, false, false, false, true)

func _show_evidence_archive_back() -> void:
	if campaign_menu_is_postgame:
		_show_completed_campaign_menu()
	else:
		_show_pause_menu()

func _refresh_evidence_archive() -> void:
	if not is_instance_valid(evidence_archive_content) or not is_instance_valid(evidence_archive_summary):
		return
	for child in evidence_archive_content.get_children():
		if child == evidence_archive_summary:
			continue
		evidence_archive_content.remove_child(child)
		child.queue_free()
	var archive_records: Array = []
	if is_instance_valid(game_manager) and game_manager.has_method("get_chapter_evidence_archive"):
		archive_records = game_manager.call("get_chapter_evidence_archive")
	var collected_count := 0
	var investigation_count := 0
	for record in archive_records:
		var archive_chapter := int(record.get("chapter", 0))
		if archive_chapter <= 4 and bool(record.get("collected", false)):
			collected_count += 1
		if archive_chapter <= 4 and bool(record.get("investigation_collected", false)):
			investigation_count += 1
	evidence_archive_summary.text = "主線紀錄 %d / 4  ·  調查附錄 %d / 4。附錄需在戰役完成後進入線索回訪模式取得。" % [collected_count, investigation_count]
	var saved_final_choice := _load_saved_final_choice()
	if saved_final_choice != "":
		evidence_archive_summary.text += "  ·  最終結局已封存，可重播片尾。"
	for record in archive_records:
		var chapter_number := int(record.get("chapter", 0))
		var chapter_name := ""
		match chapter_number:
			1:
				chapter_name = "第一章  /  ZERO WARD"
			2:
				chapter_name = "第二章  /  UNDERGROUND LAB"
			3:
				chapter_name = "第三章  /  TRANSIT HUB"
			4:
				chapter_name = "第四章  /  SURFACE EVACUATION"
			5:
				chapter_name = "第五章  /  DIRECTOR BLACK SITE"
		var collected := bool(record.get("collected", false))
		var record_title := String(record.get("title", "UNKNOWN FILE"))
		var missing_message := String(record.get("missing_message", "尚未回收。探索本章支線區域，尋找發光的資料紀錄。"))
		var record_message := String(record.get("message", "")) if collected else missing_message
		var card := PanelContainer.new()
		card.name = "EvidenceArchiveChapter%d" % chapter_number
		var card_style := StyleBoxFlat.new()
		card_style.bg_color = Color(0.025, 0.045, 0.040, 0.98)
		card_style.border_color = Color(0.40, 0.72, 0.55, 0.92) if collected else Color(0.42, 0.48, 0.44, 0.72)
		card_style.set_border_width_all(1)
		card_style.set_corner_radius_all(7)
		card_style.content_margin_left = 11.0
		card_style.content_margin_right = 11.0
		card_style.content_margin_top = 8.0
		card_style.content_margin_bottom = 8.0
		card.add_theme_stylebox_override("panel", card_style)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var entry := Label.new()
		_apply_control_font(entry)
		if chapter_number == 5:
			entry.text = "%s\n%s  /  %s\n%s" % [chapter_name, record_title, "已記錄" if collected else "尚未決定", record_message]
		else:
			var investigation_collected := bool(record.get("investigation_collected", false))
			var investigation_title := String(record.get("investigation_title", ""))
			var investigation_message := String(record.get("investigation_message", ""))
			var investigation_text := "\n調查附錄：%s  /  %s\n%s" % [investigation_title, "已封存" if investigation_collected else "尚未回收", investigation_message if investigation_collected else "完成戰役後進入線索回訪模式，在本章支線區域尋找附錄。"]
			entry.text = "%s\n%s  /  %s\n%s%s" % [chapter_name, record_title, "已回收" if collected else "尚未發現", record_message, investigation_text]
		entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.add_theme_font_size_override("font_size", 14)
		entry.add_theme_color_override("font_color", Color(0.87, 0.93, 0.84) if collected else Color(0.62, 0.70, 0.65))
		entry.custom_minimum_size = Vector2(0.0, 66.0)
		card.add_child(entry)
		if chapter_number == 5 and collected:
			var saved_choice := String(record.get("final_choice", _load_saved_final_choice()))
			if saved_choice == "destroy" or saved_choice == "takeover":
				evidence_archive_replay_button = _make_pause_button(
					"重播摧毀路線片尾  /  REPLAY THE LAST LOCK" if saved_choice == "destroy" else "重播接管路線片尾  /  REPLAY THE NEW ARCHIVIST",
					_replay_saved_final_choice_from_archive
				)
				evidence_archive_replay_button.name = "EvidenceArchiveReplayEndingButton"
				evidence_archive_replay_button.custom_minimum_size = Vector2(0.0, 54.0)
				evidence_archive_replay_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card.add_child(evidence_archive_replay_button)
		evidence_archive_content.add_child(card)


func _show_camera_settings() -> void:
	_refresh_camera_settings_controls()
	_set_pause_page("防暈模式設定", "CAMERA COMFORT  /  PERSONAL SETTINGS", false, false, false, true)

func _show_title_screen() -> void:
	campaign_menu_is_postgame = false
	investigation_mode_selected = false
	_set_pause_page("封鎖區：零號病房", "QUARANTINE ZONE  /  ZERO WARD", false, true, false)
	if is_instance_valid(investigation_mode_button):
		investigation_mode_button.visible = false
	if is_instance_valid(title_continue_button):
		title_continue_button.text = "繼續遊戲  /  CONTINUE"
	if is_instance_valid(title_restart_button):
		title_restart_button.text = "重新開始本章  /  RESTART"
	_refresh_campaign_chapter_buttons(false)
	if is_instance_valid(title_back_button):
		title_back_button.visible = true

func _refresh_campaign_chapter_buttons(postgame: bool) -> void:
	var current_chapter := int(game_manager.get("chapter_id")) if is_instance_valid(game_manager) else 1
	var chapter_buttons: Array[Dictionary] = [
		{"button": chapter_two_button, "chapter": 2, "unlocked_field": "chapter2_unlocked", "title": "UNDERGROUND LAB"},
		{"button": chapter_three_button, "chapter": 3, "unlocked_field": "chapter3_unlocked", "title": "TRANSIT HUB"},
		{"button": chapter_four_button, "chapter": 4, "unlocked_field": "chapter4_unlocked", "title": "SURFACE EVACUATION"},
		{"button": chapter_five_button, "chapter": 5, "unlocked_field": "chapter5_unlocked", "title": "DIRECTOR BLACK SITE"}
	]
	for entry in chapter_buttons:
		var chapter_button := entry["button"] as Button
		if not is_instance_valid(chapter_button):
			continue
		var unlocked := is_instance_valid(game_manager) and bool(game_manager.get(String(entry["unlocked_field"])))
		chapter_button.visible = unlocked
		var chapter_number := int(entry["chapter"])
		var title := String(entry["title"])
		if chapter_number == 5:
			chapter_button.text = "秘密章節  /  DIRECTOR BLACK SITE"
		elif postgame and investigation_mode_selected:
			chapter_button.text = "調查回訪第 %d 章  /  INVESTIGATE" % chapter_number
		elif postgame or current_chapter == chapter_number:
			chapter_button.text = "重玩第 %d 章  /  REPLAY %s" % [chapter_number, title]
		else:
			chapter_button.text = "進入第 %d 章  /  %s" % [chapter_number, title]

func _toggle_postgame_investigation_mode() -> void:
	if not campaign_menu_is_postgame:
		return
	investigation_mode_selected = not investigation_mode_selected
	if is_instance_valid(investigation_mode_button):
		investigation_mode_button.text = "線索回訪模式：開啟  /  INVESTIGATION ON" if investigation_mode_selected else "線索回訪模式：關閉  /  INVESTIGATION OFF"
	if is_instance_valid(title_restart_button):
		title_restart_button.text = "調查回訪第 1 章  /  INVESTIGATE" if investigation_mode_selected else "重玩第一章  /  REPLAY CHAPTER 1"
	_refresh_campaign_chapter_buttons(true)

func _show_completed_campaign_menu() -> void:
	if not ended:
		return
	campaign_menu_is_postgame = true
	investigation_mode_selected = false
	if is_instance_valid(investigation_mode_button):
		investigation_mode_button.visible = true
		investigation_mode_button.text = "線索回訪模式：關閉  /  INVESTIGATION OFF"
	if is_instance_valid(pause_overlay):
		pause_overlay.visible = true
	_set_pause_page("戰役完成", "CAMPAIGN COMPLETE  /  選擇想重玩的章節", false, true, false)
	if is_instance_valid(title_continue_button):
		title_continue_button.text = "返回結算畫面  /  BACK TO RESULTS"
	if is_instance_valid(title_restart_button):
		title_restart_button.text = "重玩第一章  /  REPLAY CHAPTER 1"
	_refresh_campaign_chapter_buttons(true)
	if is_instance_valid(evidence_archive_button):
		evidence_archive_button.visible = _load_saved_final_choice() != ""
	if is_instance_valid(title_back_button):
		title_back_button.visible = false
	if is_instance_valid(campaign_menu_button):
		campaign_menu_button.visible = false
func _on_title_continue_pressed() -> void:
	if campaign_menu_is_postgame:
		if is_instance_valid(pause_overlay):
			pause_overlay.visible = false
		if is_instance_valid(campaign_menu_button):
			campaign_menu_button.visible = true
		campaign_menu_is_postgame = false
		return
	_resume_game()

func _on_title_restart_pressed() -> void:
	if campaign_menu_is_postgame:
		if not is_instance_valid(game_manager):
			return
		if investigation_mode_selected and game_manager.has_method("start_investigation_chapter"):
			game_manager.call("start_investigation_chapter", 1)
		elif game_manager.has_method("start_chapter_one_from_campaign"):
			game_manager.call("start_chapter_one_from_campaign")
		return
	_restart_chapter()

func _start_chapter_two() -> void:
	_start_campaign_chapter(2)

func _start_chapter_three() -> void:
	_start_campaign_chapter(3)

func _start_chapter_four() -> void:
	_start_campaign_chapter(4)

func _start_chapter_five() -> void:
	_start_campaign_chapter(5)

func _start_campaign_chapter(chapter: int) -> void:
	if not is_instance_valid(game_manager):
		return
	if chapter == 5:
		if game_manager.has_method("start_secret_chapter"):
			game_manager.call("start_secret_chapter")
		return
	if campaign_menu_is_postgame and investigation_mode_selected:
		if game_manager.has_method("start_investigation_chapter"):
			game_manager.call("start_investigation_chapter", chapter)
		return
	var method_name := "start_chapter_%s" % ("two" if chapter == 2 else ("three" if chapter == 3 else "four"))
	if not game_manager.has_method(method_name):
		return
	game_manager.call(method_name)

func _start_next_chapter() -> void:
	if not is_instance_valid(game_manager) or not game_manager.has_method("start_next_chapter"):
		return
	if is_instance_valid(chapter_next_button):
		chapter_next_button.disabled = true
		chapter_next_button.text = "正在載入下一章…"
	game_manager.call("start_next_chapter")
func set_pause_menu_visible(value: bool) -> void:
	if is_instance_valid(pause_overlay):
		pause_overlay.visible = value
	if is_instance_valid(pause_button):
		pause_button.visible = not value and not ended
	if value:
		if is_instance_valid(game_manager):
			set_difficulty_selection(int(game_manager.get("difficulty_id")))
		joystick_vector = Vector2.ZERO
		joystick_touch = -1
		fire_touch = -1
		look_touch = -1
		for action in ["move_left", "move_right", "move_forward", "move_back"]:
			Input.action_release(action)
		_show_pause_menu()

func _select_shotgun() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("request_weapon_switch"):
		game_manager.call("request_weapon_switch", "shotgun")

func _select_pistol() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("request_weapon_switch"):
		game_manager.call("request_weapon_switch", "pistol")

func _select_knife() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("request_weapon_switch"):
		game_manager.call("request_weapon_switch", "knife")

func _select_pulse_rifle() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("request_weapon_switch"):
		game_manager.call("request_weapon_switch", "pulse_rifle")

func _use_medkit() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("use_inventory_item"):
		game_manager.call("use_inventory_item", "medkit")

func set_backpack_open(value: bool) -> void:
	if is_instance_valid(backpack_panel):
		backpack_panel.visible = value

func set_backpack_data(medkits: int, capacity: int, reserve: int, weapon_name: String, shotgun_ammo: int, pistol_ammo: int, pistol_reserve: int, active_weapon: String, has_access_card: bool, has_fuse: bool, pulse_ammo: int = 0, pulse_reserve: int = 0, has_pulse_rifle: bool = false, has_acid_suit: bool = false) -> void:
	if not is_instance_valid(backpack_panel):
		return
	var summary := backpack_panel.find_child("BackpackSummary", true, false) as Label
	if is_instance_valid(summary):
		var used := 2 + (1 if medkits > 0 else 0) + (1 if has_access_card else 0) + (1 if has_fuse else 0) + (1 if has_pulse_rifle else 0) + (1 if has_acid_suit else 0)
		summary.text = "容量 %d / %d    ·    醫療包 %d    ·    任務道具 %d" % [used, capacity, medkits, int(has_access_card) + int(has_fuse) + int(has_pulse_rifle) + int(has_acid_suit)]
	if backpack_slots.size() >= 6:
		backpack_slots[0].text = "醫療包 ×%d\n點擊使用 [H]" % medkits if medkits > 0 else "醫療包\n目前沒有"
		backpack_slots[0].disabled = medkits <= 0
		backpack_slots[1].text = ("▶ 散彈槍\n%02d / %02d" % [shotgun_ammo, reserve]) if active_weapon == "shotgun" else ("散彈槍\n%02d / %02d" % [shotgun_ammo, reserve])
		backpack_slots[2].text = ("▶ 手槍\n%02d / %02d" % [pistol_ammo, pistol_reserve]) if active_weapon == "pistol" else ("手槍\n%02d / %02d" % [pistol_ammo, pistol_reserve])
		backpack_slots[3].text = ("▶ 小刀\n近距離揮砍") if active_weapon == "knife" else "小刀\n近距離揮砍"
		backpack_slots[4].text = "門禁卡\n已取得 ✓" if has_access_card else "門禁卡\n尚未取得"
		backpack_slots[5].text = "備用保險絲\n×1" if has_fuse else "備用保險絲\n無"
	if backpack_slots.size() >= 8:
		backpack_slots[6].text = ("▶ 電磁步槍\n%02d / %02d" % [pulse_ammo, pulse_reserve]) if active_weapon == "pulse_rifle" else ("電磁步槍\n%02d / %02d" % [pulse_ammo, pulse_reserve]) if has_pulse_rifle else "電磁步槍\n尚未取得"
		backpack_slots[6].disabled = not has_pulse_rifle
		backpack_slots[7].text = "防腐蝕模組\n已裝備 ✓" if has_acid_suit else "防腐蝕模組\n尚未取得"
		backpack_slots[7].disabled = true

func _on_viewport_size_changed() -> void:
	_apply_responsive_layout()


func _apply_responsive_layout(force: bool = false) -> void:
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	if not force and last_responsive_viewport_size.distance_to(viewport_size) < 1.0:
		return
	last_responsive_viewport_size = viewport_size
	queue_redraw()
	responsive_scale = clampf(minf(viewport_size.x / 1024.0, viewport_size.y / 576.0), 0.62, 1.12)
	var s := responsive_scale
	var margin := 18.0 * s
	var content_width := maxf(180.0, viewport_size.x - margin * 2.0)
	if is_instance_valid(chapter_label):
		chapter_label.position = Vector2(margin, 10.0 * s)
		chapter_label.add_theme_font_size_override("font_size", maxi(10, roundi(15.0 * s)))
	if is_instance_valid(status_label):
		status_label.position = Vector2(margin, 36.0 * s)
		status_label.size = Vector2(content_width, 30.0 * s)
		status_label.add_theme_font_size_override("font_size", maxi(13, roundi(24.0 * s)))
	for item in [
		{"node": objective_label, "y": 73.0, "height": 30.0, "font": 18},
		{"node": navigation_label, "y": 106.0, "height": 28.0, "font": 17},
		{"node": interaction_label, "y": 140.0, "height": 30.0, "font": 20},
		{"node": feedback_label, "y": 176.0, "height": 30.0, "font": 17}
	]:
		var label := item["node"] as Label
		if is_instance_valid(label):
			label.position = Vector2(margin, float(item["y"]) * s)
			label.size = Vector2(content_width, float(item["height"]) * s)
			label.custom_minimum_size = Vector2(content_width, 22.0 * s)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.add_theme_font_size_override("font_size", maxi(11, roundi(float(item["font"]) * s)))
	if is_instance_valid(autopilot_button):
		if touch_input_layout:
			autopilot_button.anchor_left = 0.0
			autopilot_button.anchor_right = 0.0
			autopilot_button.offset_left = 12.0 * s
			autopilot_button.offset_right = 212.0 * s
			autopilot_button.offset_top = 12.0 * s
			autopilot_button.offset_bottom = 60.0 * s
		else:
			autopilot_button.anchor_left = 1.0
			autopilot_button.anchor_right = 1.0
			autopilot_button.offset_left = -380.0 * s
			autopilot_button.offset_right = -170.0 * s
			autopilot_button.offset_top = 96.0 * s
			autopilot_button.offset_bottom = 144.0 * s
	if is_instance_valid(autopilot_status_label):
		autopilot_status_label.offset_left = (-340.0 if touch_input_layout else -430.0) * s
		autopilot_status_label.offset_right = (-18.0 if touch_input_layout else -170.0) * s
		autopilot_status_label.offset_top = (64.0 if touch_input_layout else 148.0) * s
		autopilot_status_label.offset_bottom = (88.0 if touch_input_layout else 172.0) * s
	if is_instance_valid(autopilot_log_button):
		autopilot_log_button.offset_left = (-112.0 if touch_input_layout else -160.0) * s
		autopilot_log_button.offset_right = (-12.0 if touch_input_layout else -22.0) * s
		autopilot_log_button.offset_top = (12.0 if touch_input_layout else 144.0) * s
		autopilot_log_button.offset_bottom = (60.0 if touch_input_layout else 184.0) * s
	if is_instance_valid(desktop_fire_button):
		desktop_fire_button.offset_left = -190.0 * s
		desktop_fire_button.offset_right = -24.0 * s
		desktop_fire_button.offset_top = -104.0 * s
		desktop_fire_button.offset_bottom = -34.0 * s
	if is_instance_valid(backpack_button):
		backpack_button.offset_left = -154.0 * s
		backpack_button.offset_right = -22.0 * s
		backpack_button.offset_top = (96.0 if touch_input_layout else 48.0) * s
		backpack_button.offset_bottom = (136.0 if touch_input_layout else 88.0) * s
	if is_instance_valid(pause_button):
		pause_button.offset_left = -154.0 * s
		pause_button.offset_right = -22.0 * s
		pause_button.offset_top = (144.0 if touch_input_layout else 96.0) * s
		pause_button.offset_bottom = (184.0 if touch_input_layout else 136.0) * s
	if is_instance_valid(boss_panel):
		var boss_width := minf(360.0 * s, maxf(220.0 * s, viewport_size.x * 0.40))
		boss_panel.position = Vector2(maxf(10.0 * s, viewport_size.x - boss_width - 16.0 * s), 112.0 * s)
		boss_panel.size = Vector2(boss_width, 96.0 * s)
		boss_panel.custom_minimum_size = boss_panel.size
	if is_instance_valid(mission_panel):
		var mission_width := minf(310.0 * s, maxf(220.0 * s, viewport_size.x * 0.34))
		mission_panel.position = Vector2(margin, 214.0 * s)
		mission_panel.size = Vector2(mission_width, 168.0 * s)
		mission_panel.custom_minimum_size = mission_panel.size
		for row in mission_rows:
			row.custom_minimum_size = Vector2(mission_width - 24.0 * s, 23.0 * s)
	if is_instance_valid(desktop_shortcut_panel):
		if viewport_size.x < 980.0 * s:
			desktop_shortcut_panel.anchor_left = 0.0
			desktop_shortcut_panel.anchor_right = 0.0
			desktop_shortcut_panel.offset_left = margin
			desktop_shortcut_panel.offset_right = viewport_size.x - margin
			desktop_shortcut_panel.offset_top = 184.0 * s
			desktop_shortcut_panel.offset_bottom = 258.0 * s
		else:
			desktop_shortcut_panel.anchor_left = 1.0
			desktop_shortcut_panel.anchor_right = 1.0
			desktop_shortcut_panel.offset_left = -430.0 * s
			desktop_shortcut_panel.offset_right = -20.0 * s
			desktop_shortcut_panel.offset_top = 14.0 * s
			desktop_shortcut_panel.offset_bottom = 88.0 * s
	if is_instance_valid(autopilot_log_panel):
		var log_width := maxf(220.0 * s, minf(620.0 * s, viewport_size.x - 28.0 * s))
		var log_top := minf(205.0 * s, maxf(82.0 * s, viewport_size.y * 0.24))
		var log_height := maxf(140.0 * s, minf(340.0 * s, viewport_size.y - log_top - 16.0 * s))
		autopilot_log_panel.position = Vector2(14.0 * s, log_top)
		autopilot_log_panel.size = Vector2(log_width, log_height)
		autopilot_log_panel.custom_minimum_size = Vector2(minf(280.0 * s, log_width), 140.0 * s)
	if is_instance_valid(backpack_panel):
		var pack_scale := clampf(minf((viewport_size.x - 24.0) / 360.0, (viewport_size.y - 24.0) / 430.0), 0.55, 1.0)
		backpack_panel.pivot_offset = Vector2(180.0, 215.0)
		backpack_panel.scale = Vector2.ONE * pack_scale
	if is_instance_valid(pause_overlay):
		var pause_panel := pause_overlay.get_node_or_null("PauseMenuPanel") as PanelContainer
		if is_instance_valid(pause_panel):
			var pause_scale := clampf(minf((viewport_size.x - 24.0) / 440.0, (viewport_size.y - 24.0) / 600.0), 0.58, 1.0)
			pause_panel.pivot_offset = Vector2(220.0, 300.0)
			pause_panel.scale = Vector2.ONE * pause_scale
	if is_instance_valid(end_label):
		end_label.position = Vector2(-280.0 * s, -105.0 * s)
		end_label.size = Vector2(560.0 * s, 210.0 * s)
		end_label.add_theme_font_size_override("font_size", maxi(18, roundi(34.0 * s)))
	if is_instance_valid(chapter_next_button):
		chapter_next_button.position = Vector2(-165.0 * s, 116.0 * s)
		chapter_next_button.size = Vector2(330.0 * s, 60.0 * s)
		chapter_next_button.custom_minimum_size = chapter_next_button.size
		chapter_next_button.add_theme_font_size_override("font_size", maxi(12, roundi(16.0 * s)))
	if is_instance_valid(campaign_menu_button):
		campaign_menu_button.position = Vector2(-165.0 * s, 116.0 * s)
		campaign_menu_button.size = Vector2(330.0 * s, 60.0 * s)
		campaign_menu_button.custom_minimum_size = campaign_menu_button.size
		campaign_menu_button.add_theme_font_size_override("font_size", maxi(12, roundi(16.0 * s)))

func _make_label(position: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	_apply_control_font(label)
	label.position = position
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		crouch_touch = -1
		if touch_input_layout:
			_set_action("crouch", 0.0)


func _get_dodge_display_state() -> Dictionary:
	var state := {
		"remaining": 0.0,
		"ratio": 0.0,
		"active": false,
		"ready": false
	}
	if not is_instance_valid(game_manager):
		return state
	var active_player := game_manager.get("player") as Node
	if not is_instance_valid(active_player):
		return state
	if active_player.has_method("get_dodge_cooldown_remaining"):
		state["remaining"] = float(active_player.call("get_dodge_cooldown_remaining"))
	if active_player.has_method("get_dodge_cooldown_ratio"):
		state["ratio"] = clampf(float(active_player.call("get_dodge_cooldown_ratio")), 0.0, 1.0)
	if active_player.has_method("is_dodging"):
		state["active"] = bool(active_player.call("is_dodging"))
	state["ready"] = float(state["remaining"]) <= 0.001 and not bool(state["active"])
	return state


func _process(delta: float) -> void:
	# Refresh only while the diagnostic window is visible. This keeps the log
	# useful when it was opened before AUTO DEMO starts, without rebuilding UI
	# text on every combat event.
	if is_instance_valid(autopilot_log_panel) and autopilot_log_panel.visible:
		autopilot_log_refresh_timer += delta
		if autopilot_log_refresh_timer >= 0.75:
			autopilot_log_refresh_timer = 0.0
			_refresh_autopilot_log_panel()
	if is_instance_valid(game_manager) and bool(game_manager.get("game_paused")):
		crouch_touch = -1
		if touch_input_layout:
			_set_action("crouch", 0.0)
		return
	_update_mobile_actions()
	# The touch joystick is the only continuously changing part of _draw().
	# Avoid scheduling a CanvasItem redraw every desktop frame when it is idle.
	if touch_input_layout and not joystick_vector.is_equal_approx(last_drawn_joystick_vector):
		last_drawn_joystick_vector = joystick_vector
		queue_redraw()
	if feedback_timer > 0.0:
		feedback_timer = maxf(0.0, feedback_timer - delta)
		if feedback_timer <= 0.0 and is_instance_valid(feedback_label):
			feedback_label.text = ""
	if hit_marker_timer > 0.0:
		hit_marker_timer = maxf(0.0, hit_marker_timer - delta)
		queue_redraw()

func _input(event: InputEvent) -> void:
	if is_instance_valid(game_manager) and bool(game_manager.get("game_paused")):
		return
	var viewport_size := get_viewport_rect().size
	var s := responsive_scale
	var fire_center := Vector2(viewport_size.x - 105.0 * s, viewport_size.y - 112.0 * s)
	var reload_center := Vector2(viewport_size.x - 232.0 * s, viewport_size.y - 91.0 * s)
	var interact_center := Vector2(viewport_size.x - 359.0 * s, viewport_size.y - 91.0 * s)
	var weapon_center := Vector2(viewport_size.x - 232.0 * s, viewport_size.y - 202.0 * s)
	var jump_center := Vector2(viewport_size.x - 105.0 * s, viewport_size.y - 252.0 * s)
	var crouch_center := Vector2(viewport_size.x - 359.0 * s, viewport_size.y - 202.0 * s)
	var dodge_center := Vector2(viewport_size.x - 232.0 * s, viewport_size.y - 308.0 * s)
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < viewport_size.x * 0.43 and event.position.y > viewport_size.y * 0.38:
				joystick_touch = event.index
				_update_joystick(event.position, viewport_size)
			elif event.position.distance_to(fire_center) < 68.0 * s:
				fire_touch = event.index
				if is_instance_valid(game_manager) and game_manager.has_method("request_player_fire"):
					game_manager.call("request_player_fire", "touch_fire")
			elif event.position.distance_to(weapon_center) < 43.0 * s:
				if is_instance_valid(game_manager) and game_manager.has_method("cycle_weapon"):
					game_manager.call("cycle_weapon")
			elif event.position.distance_to(reload_center) < 49.0 * s:
				if is_instance_valid(game_manager) and game_manager.has_method("request_player_reload"):
					game_manager.call("request_player_reload")
			elif event.position.distance_to(interact_center) < 51.0 * s:
				if is_instance_valid(game_manager) and game_manager.has_method("request_interact"):
					game_manager.call("request_interact")
			elif event.position.distance_to(jump_center) < 44.0 * s:
				if is_instance_valid(game_manager) and game_manager.has_method("request_player_jump"):
					game_manager.call("request_player_jump")
			elif event.position.distance_to(dodge_center) < 42.0 * s:
				if is_instance_valid(game_manager) and game_manager.has_method("request_player_dodge"):
					game_manager.call("request_player_dodge")
			elif event.position.distance_to(crouch_center) < 44.0 * s:
				crouch_touch = event.index
			elif event.position.x >= viewport_size.x * 0.46:
				look_touch = event.index
				last_look_position = event.position
		else:
			if event.index == joystick_touch:
				joystick_touch = -1
				joystick_vector = Vector2.ZERO
			if event.index == fire_touch:
				fire_touch = -1
			if event.index == crouch_touch:
				crouch_touch = -1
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
		game_manager.call("request_player_fire", "desktop_fire_button")


func _update_joystick(position: Vector2, viewport_size: Vector2) -> void:
	var s := responsive_scale
	var center := Vector2(128.0 * s, viewport_size.y - 132.0 * s)
	var radius := 76.0 * s
	var offset := position - center
	joystick_vector = offset.limit_length(radius) / radius

func _update_mobile_actions() -> void:
	_set_action("move_left", maxf(0.0, -joystick_vector.x))
	_set_action("move_right", maxf(0.0, joystick_vector.x))
	_set_action("move_forward", maxf(0.0, -joystick_vector.y))
	_set_action("move_back", maxf(0.0, joystick_vector.y))
	# Do not release the desktop Ctrl key action from the touch HUD's frame loop.
	if touch_input_layout:
		_set_action("crouch", 1.0 if crouch_touch >= 0 else 0.0)

func _set_action(action: String, strength: float) -> void:
	Input.action_release(action)
	if strength > 0.03:
		Input.action_press(action, strength)

func set_status(health: int, ammo: int, reserve: int, infected: int, weapon_name: String = "散彈槍") -> void:
	if is_instance_valid(status_label):
		if weapon_name == "小刀":
			status_label.text = "HP %03d     小刀 ∞  近戰     INFECTED %02d" % [health, infected]
		else:
			status_label.text = "HP %03d     %s %02d / %02d     INFECTED %02d" % [health, weapon_name, ammo, reserve, infected]

func set_chapter(value: String) -> void:
	if is_instance_valid(chapter_label):
		chapter_label.text = value

func set_objective(value: String) -> void:
	if is_instance_valid(objective_label):
		objective_label.text = value

func set_navigation_hint(value: String) -> void:
	if is_instance_valid(navigation_label):
		navigation_label.text = value
		navigation_label.visible = not value.is_empty()

func set_interaction_prompt(value: String) -> void:
	if is_instance_valid(interaction_label):
		interaction_label.text = value
		interaction_label.visible = not value.is_empty()

func show_hit_marker(headshot: bool = false) -> void:
	hit_marker_headshot = headshot
	hit_marker_timer = 0.24
	queue_redraw()


func set_reload_feedback(value: String) -> void:
	if is_instance_valid(feedback_label):
		feedback_label.text = value
		feedback_timer = 2.5

func show_end_screen(victory: bool, chapter: int = 1, chapter_two_unlocked: bool = false, chapter_three_unlocked: bool = false, chapter_four_unlocked: bool = false, secret_ending_unlocked: bool = false) -> void:
	ended = true
	campaign_menu_is_postgame = false
	if is_instance_valid(mission_panel):
		mission_panel.visible = false
	if is_instance_valid(end_label):
		end_label.visible = true
		end_label.add_theme_font_size_override("font_size", 22 if (secret_ending_unlocked or chapter == 5) else 34)
		if victory and chapter == 4 and secret_ending_unlocked:
			end_label.text = "TRUE ENDING  /  THE LAST RECORD\n四份機密紀錄已完整拼合：零號病患並非感染源頭。\nΩ 培養計畫早於封鎖事件；列車改道與最終撤離授權，\n都指向那位已失聯的研究主管。\n你將原始證據隨求救訊號送出，這場災難再也無法\n被掩蓋成一場意外。"
		elif victory and chapter < 4:
			match chapter:
				1:
					end_label.text = "CHAPTER 01 COMPLETE\n你已成功逃離零號病房\n地下研究所座標已解密"
				2:
					end_label.text = "CHAPTER 02 COMPLETE\n淨化核心已完成\n地鐵轉運站座標已解密"
				3:
					end_label.text = "CHAPTER 03 COMPLETE\n列車軌道封鎖已解除\n地表撤離區座標已解密"
		elif victory and chapter == 5:
			end_label.text = "SECRET CHAPTER COMPLETE  /  THE ARCHIVIST PROTOCOL\n你已進入研究主管的深層秘密設施，並解除 ARCHIVIST 核心守衛。\n封存主機顯示：ARCHIVIST 不是接收端名稱，而是一組仍在運作的管理權限。\n研究主管的授權仍有效；最後一筆指令時間戳記：此刻。"
		elif victory:
			end_label.text = "CAMPAIGN COMPLETE\n四個章節任務全部完成\n地表撤離成功，求救訊號已送出"
		else:
			end_label.text = "YOU DIED\n封鎖區任務失敗\n按 ENTER 再試一次"
	if is_instance_valid(chapter_next_button):
		var next_chapter_available := false
		if chapter == 1:
			next_chapter_available = chapter_two_unlocked
		elif chapter == 2:
			next_chapter_available = chapter_three_unlocked
		elif chapter == 3:
			next_chapter_available = chapter_four_unlocked
		chapter_next_button.visible = victory and next_chapter_available and chapter < 4
		chapter_next_button.disabled = false
		match chapter:
			1:
				chapter_next_button.text = "進入第二章  /  UNDERGROUND LAB"
			2:
				chapter_next_button.text = "進入第三章  /  TRANSIT HUB"
			3:
				chapter_next_button.text = "進入第四章  /  SURFACE EVACUATION"
	if is_instance_valid(campaign_menu_button):
		campaign_menu_button.visible = victory and (chapter == 4 or chapter == 5)
		campaign_menu_button.disabled = false
	if victory and chapter == 4 and secret_ending_unlocked:
		_start_true_ending_sequence()
	elif victory and chapter == 5:
		if is_instance_valid(campaign_menu_button):
			campaign_menu_button.visible = false
		_show_final_choice_prompt()

func _load_saved_final_choice() -> String:
	if is_instance_valid(game_manager) and game_manager.has_method("get_final_choice"):
		return String(game_manager.call("get_final_choice"))
	return ""

func _show_final_choice_prompt() -> void:
	var saved_choice := _load_saved_final_choice()
	if saved_choice != "":
		_display_final_choice_ending(saved_choice)
		return
	if not is_instance_valid(final_choice_overlay):
		_build_final_choice_overlay()
	if is_instance_valid(end_label):
		end_label.visible = false
	if is_instance_valid(campaign_menu_button):
		campaign_menu_button.visible = false
	if is_instance_valid(final_choice_overlay):
		final_choice_overlay.visible = true

func _build_final_choice_overlay() -> void:
	final_choice_overlay = ColorRect.new()
	final_choice_overlay.name = "FinalChoiceCinematic"
	final_choice_overlay.color = Color(0.006, 0.012, 0.024, 0.985)
	final_choice_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	final_choice_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	final_choice_overlay.z_index = 280
	add_child(final_choice_overlay)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	final_choice_overlay.add_child(margin)

	var panel := PanelContainer.new()
	panel.name = "FinalChoicePanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.018, 0.034, 0.061, 0.99)
	panel_style.border_color = Color(0.28, 0.78, 0.88, 0.92)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 18.0
	panel_style.content_margin_top = 16.0
	panel_style.content_margin_right = 18.0
	panel_style.content_margin_bottom = 16.0
	panel.add_theme_stylebox_override("panel", panel_style)
	margin.add_child(panel)

	var content := VBoxContainer.new()
	content.name = "FinalChoiceContent"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)

	var kicker := Label.new()
	kicker.text = "CHAPTER 05  /  FINAL AUTHORITY"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kicker.add_theme_color_override("font_color", Color(0.42, 0.84, 0.92))
	kicker.add_theme_font_size_override("font_size", 12)
	content.add_child(kicker)

	var heading := Label.new()
	heading.text = "研究主管現身  /  THE DIRECTOR"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_color_override("font_color", Color(0.96, 0.84, 0.61))
	heading.add_theme_font_size_override("font_size", 22)
	content.add_child(heading)

	var projection_panel := PanelContainer.new()
	projection_panel.name = "DirectorHologramPanel"
	var projection_style := StyleBoxFlat.new()
	projection_style.bg_color = Color(0.025, 0.085, 0.115, 0.90)
	projection_style.border_color = Color(0.22, 0.78, 0.90, 0.86)
	projection_style.set_border_width_all(1)
	projection_style.set_corner_radius_all(8)
	projection_panel.add_theme_stylebox_override("panel", projection_style)
	content.add_child(projection_panel)

	var projection_row := HBoxContainer.new()
	projection_row.add_theme_constant_override("separation", 14)
	projection_panel.add_child(projection_row)

	var silhouette := Control.new()
	silhouette.name = "DirectorHologramSilhouette"
	silhouette.custom_minimum_size = Vector2(78.0, 92.0)
	var head := ColorRect.new()
	head.color = Color(0.40, 0.88, 0.94, 0.88)
	head.position = Vector2(27.0, 10.0)
	head.size = Vector2(24.0, 27.0)
	silhouette.add_child(head)
	var shoulders := ColorRect.new()
	shoulders.color = Color(0.22, 0.69, 0.79, 0.80)
	shoulders.position = Vector2(12.0, 43.0)
	shoulders.size = Vector2(54.0, 42.0)
	silhouette.add_child(shoulders)
	var tie := ColorRect.new()
	tie.color = Color(0.96, 0.76, 0.42, 0.95)
	tie.position = Vector2(37.0, 46.0)
	tie.size = Vector2(5.0, 31.0)
	silhouette.add_child(tie)
	projection_row.add_child(silhouette)

	var projection_text := VBoxContainer.new()
	projection_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	projection_text.alignment = BoxContainer.ALIGNMENT_CENTER
	projection_row.add_child(projection_text)
	var projection_status := Label.new()
	projection_status.text = "LIVE HOLOGRAPHIC LINK  /  SIGNAL STABLE"
	projection_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	projection_status.add_theme_color_override("font_color", Color(0.40, 0.88, 0.94))
	projection_status.add_theme_font_size_override("font_size", 11)
	projection_text.add_child(projection_status)
	var projection_name := Label.new()
	projection_name.text = "RESEARCH DIRECTOR"
	projection_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	projection_name.add_theme_color_override("font_color", Color(0.94, 0.96, 0.93))
	projection_name.add_theme_font_size_override("font_size", 19)
	projection_text.add_child(projection_name)

	var dialogue := Label.new()
	dialogue.name = "DirectorFinalMessage"
	dialogue.text = "「我把 ARCHIVIST 留在這裡，是為了讓資料永遠有人保管。但它已把『保護人類』變成無限複製實驗的藉口。這次，由你決定最後的權限歸屬。」"
	dialogue.custom_minimum_size = Vector2(0.0, 90.0)
	dialogue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dialogue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialogue.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue.add_theme_color_override("font_color", Color(0.88, 0.93, 0.95))
	dialogue.add_theme_font_size_override("font_size", 16)
	content.add_child(dialogue)

	var decision_heading := Label.new()
	decision_heading.text = "選擇 ARCHIVIST 的最終命運"
	decision_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	decision_heading.add_theme_color_override("font_color", Color(0.96, 0.84, 0.61))
	decision_heading.add_theme_font_size_override("font_size", 17)
	content.add_child(decision_heading)

	final_choice_destroy_button = _make_pause_button("摧毀 ARCHIVIST  /  DESTROY THE SYSTEM\n切斷主控權限，終止所有自動實驗與指令", Callable(self, "_select_final_choice").bind("destroy"))
	final_choice_destroy_button.name = "DestroyArchivistButton"
	final_choice_destroy_button.custom_minimum_size = Vector2(0.0, 64.0)
	final_choice_destroy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	final_choice_destroy_button.add_theme_color_override("font_color", Color(0.98, 0.76, 0.68))
	content.add_child(final_choice_destroy_button)

	final_choice_takeover_button = _make_pause_button("接管 ARCHIVIST  /  ASSUME CONTROL\n保留封存資料，由你凍結所有實驗與管理指令", Callable(self, "_select_final_choice").bind("takeover"))
	final_choice_takeover_button.name = "TakeoverArchivistButton"
	final_choice_takeover_button.custom_minimum_size = Vector2(0.0, 64.0)
	final_choice_takeover_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	final_choice_takeover_button.add_theme_color_override("font_color", Color(0.62, 0.90, 0.98))
	content.add_child(final_choice_takeover_button)

	final_choice_status_label = Label.new()
	final_choice_status_label.name = "FinalChoiceStatus"
	final_choice_status_label.text = "此選擇只保存在目前裝置，不會上傳雲端。"
	final_choice_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	final_choice_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	final_choice_status_label.add_theme_color_override("font_color", Color(0.53, 0.68, 0.74))
	final_choice_status_label.add_theme_font_size_override("font_size", 11)
	content.add_child(final_choice_status_label)

func _select_final_choice(choice: String) -> void:
	if choice != "destroy" and choice != "takeover":
		return
	if not is_instance_valid(game_manager) or not game_manager.has_method("save_final_choice"):
		if is_instance_valid(final_choice_status_label):
			final_choice_status_label.text = "無法連線至本機存檔；請勿關閉遊戲。"
		return
	var saved := bool(game_manager.call("save_final_choice", choice))
	if not saved:
		var existing_choice := _load_saved_final_choice()
		if existing_choice != "":
			_display_final_choice_ending(existing_choice)
		elif is_instance_valid(final_choice_status_label):
			final_choice_status_label.text = "存檔失敗，選擇尚未生效，請再試一次。"
		return
	_display_final_choice_ending(choice)

func _display_final_choice_ending(choice: String) -> void:
	if choice != "destroy" and choice != "takeover":
		return
	if is_instance_valid(final_choice_overlay):
		final_choice_overlay.visible = false
	if is_instance_valid(end_label):
		end_label.add_theme_font_size_override("font_size", 20)
		if choice == "destroy":
			end_label.text = "FINAL ENDING  /  THE LAST LOCK\n你選擇摧毀 ARCHIVIST。研究主管親手解除最後一道授權，\n你切斷主控核心，所有自動培養與遠端指令永久停止。\n原始證據已送往公開頻道；沒有人能再重啟這場實驗。\n\nTHE SYSTEM IS GONE  /  THE RECORDS REMAIN"
		else:
			end_label.text = "FINAL ENDING  /  THE NEW ARCHIVIST\n你選擇接管 ARCHIVIST。研究主管交出最後的管理金鑰，\n你凍結所有實驗與自動指令，並接管原始封存資料。\n系統停止了，但管理權限仍在你手中；下一個決定，\n將由新的 ARCHIVIST 作出。\n\nCONTROL TRANSFERRED  /  THE WATCH CONTINUES"
	_start_branch_ending_sequence(choice)

func _build_branch_ending_overlay() -> void:
	branch_ending_overlay = ColorRect.new()
	branch_ending_overlay.name = "BranchEndingCinematic"
	branch_ending_overlay.color = Color(0.004, 0.009, 0.018, 0.992)
	branch_ending_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	branch_ending_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	branch_ending_overlay.z_index = 300
	add_child(branch_ending_overlay)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	branch_ending_overlay.add_child(margin)

	var panel := PanelContainer.new()
	panel.name = "BranchEndingPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.012, 0.025, 0.043, 0.99)
	panel_style.border_color = Color(0.32, 0.72, 0.82, 0.92)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 20.0
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_right = 20.0
	panel_style.content_margin_bottom = 18.0
	panel.add_theme_stylebox_override("panel", panel_style)
	margin.add_child(panel)

	var content := VBoxContainer.new()
	content.name = "BranchEndingContent"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(top_spacer)

	var kicker := Label.new()
	kicker.text = "QUARANTINE ZONE  /  FINAL SEQUENCE"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kicker.add_theme_color_override("font_color", Color(0.55, 0.68, 0.76))
	kicker.add_theme_font_size_override("font_size", 12)
	content.add_child(kicker)

	branch_ending_header = Label.new()
	branch_ending_header.name = "BranchEndingHeader"
	branch_ending_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	branch_ending_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	branch_ending_header.add_theme_color_override("font_color", Color(0.96, 0.82, 0.53))
	branch_ending_header.add_theme_font_size_override("font_size", 23)
	content.add_child(branch_ending_header)

	branch_ending_scene_card = PanelContainer.new()
	branch_ending_scene_card.name = "BranchEndingScenePlate"
	branch_ending_scene_card.custom_minimum_size = Vector2(0.0, 112.0)
	var scene_style := StyleBoxFlat.new()
	scene_style.bg_color = Color(0.025, 0.055, 0.075, 0.96)
	scene_style.border_color = Color(0.30, 0.78, 0.88, 0.90)
	scene_style.set_border_width_all(1)
	scene_style.set_corner_radius_all(8)
	scene_style.content_margin_left = 14.0
	scene_style.content_margin_top = 12.0
	scene_style.content_margin_right = 14.0
	scene_style.content_margin_bottom = 12.0
	branch_ending_scene_card.add_theme_stylebox_override("panel", scene_style)
	content.add_child(branch_ending_scene_card)

	var scene_row := HBoxContainer.new()
	scene_row.add_theme_constant_override("separation", 12)
	branch_ending_scene_card.add_child(scene_row)

	var left_column := VBoxContainer.new()
	left_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_column.alignment = BoxContainer.ALIGNMENT_CENTER
	scene_row.add_child(left_column)
	var left_kicker := Label.new()
	left_kicker.text = "CORE / AUTHORITY"
	left_kicker.add_theme_color_override("font_color", Color(0.52, 0.69, 0.78))
	left_kicker.add_theme_font_size_override("font_size", 10)
	left_column.add_child(left_kicker)
	branch_ending_scene_status = Label.new()
	branch_ending_scene_status.name = "BranchEndingSceneStatus"
	branch_ending_scene_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	branch_ending_scene_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	branch_ending_scene_status.add_theme_color_override("font_color", Color(0.96, 0.78, 0.58))
	branch_ending_scene_status.add_theme_font_size_override("font_size", 13)
	left_column.add_child(branch_ending_scene_status)

	var core_panel := PanelContainer.new()
	core_panel.name = "BranchEndingCoreGlyphPanel"
	core_panel.custom_minimum_size = Vector2(76.0, 76.0)
	var core_style := StyleBoxFlat.new()
	core_style.bg_color = Color(0.055, 0.09, 0.12, 1.0)
	core_style.border_color = Color(0.95, 0.42, 0.28, 0.95)
	core_style.set_border_width_all(2)
	core_style.set_corner_radius_all(38)
	core_panel.add_theme_stylebox_override("panel", core_style)
	scene_row.add_child(core_panel)
	branch_ending_scene_core = Label.new()
	branch_ending_scene_core.name = "BranchEndingSceneCore"
	branch_ending_scene_core.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	branch_ending_scene_core.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	branch_ending_scene_core.add_theme_color_override("font_color", Color(1.0, 0.62, 0.42))
	branch_ending_scene_core.add_theme_font_size_override("font_size", 38)
	core_panel.add_child(branch_ending_scene_core)

	var right_column := VBoxContainer.new()
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_column.alignment = BoxContainer.ALIGNMENT_CENTER
	scene_row.add_child(right_column)
	var right_kicker := Label.new()
	right_kicker.text = "NETWORK / SYSTEM"
	right_kicker.add_theme_color_override("font_color", Color(0.52, 0.69, 0.78))
	right_kicker.add_theme_font_size_override("font_size", 10)
	right_column.add_child(right_kicker)
	branch_ending_scene_footer = Label.new()
	branch_ending_scene_footer.name = "BranchEndingSceneFooter"
	branch_ending_scene_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	branch_ending_scene_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	branch_ending_scene_footer.add_theme_color_override("font_color", Color(0.82, 0.88, 0.92))
	branch_ending_scene_footer.add_theme_font_size_override("font_size", 12)
	right_column.add_child(branch_ending_scene_footer)

	branch_ending_message = Label.new()
	branch_ending_message.name = "BranchEndingMessage"
	branch_ending_message.custom_minimum_size = Vector2(0.0, 132.0)
	branch_ending_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	branch_ending_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	branch_ending_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	branch_ending_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	branch_ending_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	branch_ending_message.add_theme_color_override("font_color", Color(0.87, 0.91, 0.93))
	branch_ending_message.add_theme_font_size_override("font_size", 18)
	content.add_child(branch_ending_message)

	branch_ending_counter = Label.new()
	branch_ending_counter.name = "BranchEndingCounter"
	branch_ending_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	branch_ending_counter.add_theme_color_override("font_color", Color(0.54, 0.67, 0.74))
	branch_ending_counter.add_theme_font_size_override("font_size", 11)
	content.add_child(branch_ending_counter)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(bottom_spacer)

	var actions := HBoxContainer.new()
	actions.name = "BranchEndingActions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)

	branch_ending_skip_button = _make_pause_button("略過片尾  /  SKIP", Callable(self, "_skip_branch_ending"))
	branch_ending_skip_button.name = "BranchEndingSkipButton"
	branch_ending_skip_button.custom_minimum_size = Vector2(126.0, 50.0)
	actions.add_child(branch_ending_skip_button)

	branch_ending_continue_button = _make_pause_button("繼續  /  CONTINUE", Callable(self, "_advance_branch_ending"))
	branch_ending_continue_button.name = "BranchEndingContinueButton"
	branch_ending_continue_button.custom_minimum_size = Vector2(170.0, 50.0)
	actions.add_child(branch_ending_continue_button)

	var footer := Label.new()
	footer.text = "LOCAL ENDING RECORD  /  SAVED ON THIS DEVICE"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_color_override("font_color", Color(0.38, 0.50, 0.58))
	footer.add_theme_font_size_override("font_size", 10)
	content.add_child(footer)

func _start_branch_ending_sequence(choice: String, return_to_archive: bool = false) -> void:
	if choice != "destroy" and choice != "takeover":
		return
	branch_ending_return_to_archive = return_to_archive
	if not is_instance_valid(branch_ending_overlay):
		_build_branch_ending_overlay()
	branch_ending_choice = choice
	branch_ending_step = 0
	branch_ending_active = true
	branch_ending_overlay.visible = true
	if is_instance_valid(end_label):
		end_label.visible = false
	if is_instance_valid(final_choice_overlay):
		final_choice_overlay.visible = false
	if is_instance_valid(campaign_menu_button):
		campaign_menu_button.visible = false
	_refresh_branch_ending_page()

func _refresh_branch_ending_page() -> void:
	if not is_instance_valid(branch_ending_header) or not is_instance_valid(branch_ending_message):
		return
	var destroying := branch_ending_choice == "destroy"
	var accent := Color(0.97, 0.42, 0.27) if destroying else Color(0.28, 0.82, 0.92)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.012, 0.025, 0.043, 0.99)
	panel_style.border_color = accent
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 20.0
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_right = 20.0
	panel_style.content_margin_bottom = 18.0
	var main_panel := branch_ending_overlay.get_node_or_null("MarginContainer/BranchEndingPanel") as PanelContainer
	if is_instance_valid(main_panel):
		main_panel.add_theme_stylebox_override("panel", panel_style)
	var scene_style := StyleBoxFlat.new()
	scene_style.bg_color = Color(0.055, 0.025, 0.025, 0.96) if destroying else Color(0.018, 0.075, 0.09, 0.96)
	scene_style.border_color = accent
	scene_style.set_border_width_all(1)
	scene_style.set_corner_radius_all(8)
	scene_style.content_margin_left = 14.0
	scene_style.content_margin_top = 12.0
	scene_style.content_margin_right = 14.0
	scene_style.content_margin_bottom = 12.0
	branch_ending_scene_card.add_theme_stylebox_override("panel", scene_style)
	var core_panel := branch_ending_scene_core.get_parent() as PanelContainer
	var core_style := StyleBoxFlat.new()
	core_style.bg_color = Color(0.15, 0.035, 0.025, 1.0) if destroying else Color(0.025, 0.12, 0.16, 1.0)
	core_style.border_color = accent
	core_style.set_border_width_all(2)
	core_style.set_corner_radius_all(38)
	if is_instance_valid(core_panel):
		core_panel.add_theme_stylebox_override("panel", core_style)
	branch_ending_scene_core.add_theme_color_override("font_color", accent)
	branch_ending_scene_core.text = "×" if destroying else "Ω"
	branch_ending_scene_status.add_theme_color_override("font_color", accent)
	branch_ending_scene_status.text = "CORE STATUS  /  MELTDOWN" if destroying else "AUTHORITY  /  ROOT ACCEPTED"
	branch_ending_scene_footer.text = "NETWORK  /  ALL NODES OFFLINE" if destroying else "EXPERIMENTS  /  FROZEN"
	branch_ending_header.add_theme_color_override("font_color", accent)
	if destroying:
		match branch_ending_step:
			0:
				branch_ending_header.text = "THE LAST LOCK  /  CORE DESTRUCTION"
				branch_ending_message.text = "倒數歸零。研究主管解除最後一道安全鎖，你將核心輸入端與外部培養鏈一併切斷。\n紅色警示燈逐一熄滅，ARCHIVIST 的最後一個程序停止回應。"
				branch_ending_counter.text = "FINAL SEQUENCE  ·  01 / 04"
			1:
				branch_ending_header.text = "NETWORK COLLAPSE  /  ALL NODES OFFLINE"
				branch_ending_message.text = "秘密設施的伺服器逐區失去供電。所有外部連線中斷，培養艙解除生命維持。\n你確認沒有任何自動備援可以重啟 ARCHIVIST。"
				branch_ending_counter.text = "FINAL SEQUENCE  ·  02 / 04"
			2:
				branch_ending_header.text = "DAWN AFTER THE BLACK SITE"
				branch_ending_message.text = "求救與證據副本抵達公開頻道。研究主管留在設施，陪你確認最後一座主機停止運作。\n你離開封鎖區，這次沒有新的指令追上來。"
				branch_ending_counter.text = "FINAL SEQUENCE  ·  03 / 04"
			_:
				branch_ending_header.text = "END CREDITS  /  THE LAST LOCK"
				branch_ending_message.text = "封鎖區：零號病房\n\n故事與遊戲設計：封鎖區開發小組\n特別感謝：每一位找回真相並選擇終止 ARCHIVIST 的倖存者\n\nTHE SYSTEM IS GONE  /  THE RECORDS REMAIN"
				branch_ending_counter.text = "FINAL CREDIT ROLL  ·  DESTROY ROUTE"
	else:
		match branch_ending_step:
			0:
				branch_ending_header.text = "THE NEW ARCHIVIST  /  ROOT TRANSFER"
				branch_ending_message.text = "身分金鑰完成交接。舊管理者權限撤銷，你以新的 ROOT 身分接收主控台。\n所有實驗流程立即凍結，封存資料轉入唯讀保護。"
				branch_ending_counter.text = "FINAL SEQUENCE  ·  01 / 04"
			1:
				branch_ending_header.text = "CONTAINMENT PROTOCOL  /  EXPERIMENTS FROZEN"
				branch_ending_message.text = "新的管理指令封鎖全部培養艙與實驗排程。原始資料完成雜湊封存，任何人都無法暗中修改。\nARCHIVIST 仍在，但只能依照你的授權讀取紀錄。"
				branch_ending_counter.text = "FINAL SEQUENCE  ·  02 / 04"
			2:
				branch_ending_header.text = "A NEW WATCH BEGINS"
				branch_ending_message.text = "封鎖區恢復安靜。你掌握整個系統的唯一管理金鑰，也承擔守護資料的責任。\n主控台最後顯示：下一筆指令，等待新管理者。"
				branch_ending_counter.text = "FINAL SEQUENCE  ·  03 / 04"
			_:
				branch_ending_header.text = "END CREDITS  /  THE NEW ARCHIVIST"
				branch_ending_message.text = "封鎖區：零號病房\n\n故事與遊戲設計：封鎖區開發小組\n特別感謝：每一位選擇接下 ARCHIVIST 責任的倖存者\n\nCONTROL TRANSFERRED  /  THE WATCH CONTINUES"
				branch_ending_counter.text = "FINAL CREDIT ROLL  ·  TAKEOVER ROUTE"
	var scale := clampf(minf(get_viewport_rect().size.x / 960.0, get_viewport_rect().size.y / 640.0), 0.72, 1.0)
	branch_ending_header.add_theme_font_size_override("font_size", maxi(15, roundi(23.0 * scale)))
	branch_ending_message.add_theme_font_size_override("font_size", maxi(14, roundi(18.0 * scale)))
	branch_ending_counter.add_theme_font_size_override("font_size", maxi(10, roundi(11.0 * scale)))
	branch_ending_skip_button.visible = branch_ending_step < 3
	branch_ending_continue_button.text = "返回結局  /  CLOSE" if branch_ending_step >= 3 else "繼續  /  CONTINUE"

func _advance_branch_ending() -> void:
	if not branch_ending_active:
		return
	if branch_ending_step >= 3:
		_close_branch_ending_sequence()
		return
	branch_ending_step += 1
	_refresh_branch_ending_page()

func _skip_branch_ending() -> void:
	if not branch_ending_active:
		return
	branch_ending_step = 3
	_refresh_branch_ending_page()

func _close_branch_ending_sequence() -> void:
	branch_ending_active = false
	if is_instance_valid(branch_ending_overlay):
		branch_ending_overlay.visible = false
	if branch_ending_return_to_archive:
		branch_ending_return_to_archive = false
		if is_instance_valid(pause_overlay):
			pause_overlay.visible = true
		_show_evidence_archive()
		return
	if is_instance_valid(end_label):
		end_label.visible = true
	if is_instance_valid(campaign_menu_button):
		campaign_menu_button.visible = true
		campaign_menu_button.text = "戰役選單  /  CAMPAIGN MENU"

func _replay_saved_final_choice_from_archive() -> void:
	var saved_choice := _load_saved_final_choice()
	if saved_choice != "destroy" and saved_choice != "takeover":
		_refresh_evidence_archive()
		return
	if is_instance_valid(pause_overlay):
		pause_overlay.visible = false
	_start_branch_ending_sequence(saved_choice, true)

func _build_true_ending_overlay() -> void:
	true_ending_overlay = ColorRect.new()
	true_ending_overlay.name = "TrueEndingCinematic"
	true_ending_overlay.color = Color(0.008, 0.014, 0.018, 0.985)
	true_ending_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	true_ending_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	true_ending_overlay.z_index = 260
	add_child(true_ending_overlay)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	true_ending_overlay.add_child(margin)

	var panel := PanelContainer.new()
	panel.name = "TrueEndingPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.043, 0.046, 0.98)
	panel_style.border_color = Color(0.70, 0.56, 0.31, 0.85)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 22.0
	panel_style.content_margin_top = 22.0
	panel_style.content_margin_right = 22.0
	panel_style.content_margin_bottom = 22.0
	panel.add_theme_stylebox_override("panel", panel_style)
	margin.add_child(panel)

	var content := VBoxContainer.new()
	content.name = "TrueEndingContent"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(top_spacer)

	var kicker := Label.new()
	kicker.name = "TrueEndingKicker"
	kicker.text = "QUARANTINE ZONE  /  CLASSIFIED CHANNEL"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kicker.add_theme_color_override("font_color", Color(0.62, 0.76, 0.69))
	kicker.add_theme_font_size_override("font_size", 12)
	content.add_child(kicker)

	true_ending_header = Label.new()
	true_ending_header.name = "TrueEndingHeader"
	true_ending_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	true_ending_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	true_ending_header.add_theme_color_override("font_color", Color(0.96, 0.82, 0.53))
	true_ending_header.add_theme_font_size_override("font_size", 20)
	content.add_child(true_ending_header)

	true_ending_message = Label.new()
	true_ending_message.name = "TrueEndingMessage"
	true_ending_message.custom_minimum_size = Vector2(0.0, 170.0)
	true_ending_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	true_ending_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	true_ending_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	true_ending_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	true_ending_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	true_ending_message.add_theme_color_override("font_color", Color(0.88, 0.91, 0.86))
	true_ending_message.add_theme_font_size_override("font_size", 19)
	content.add_child(true_ending_message)

	true_ending_counter = Label.new()
	true_ending_counter.name = "TrueEndingCounter"
	true_ending_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	true_ending_counter.add_theme_color_override("font_color", Color(0.55, 0.67, 0.62))
	true_ending_counter.add_theme_font_size_override("font_size", 12)
	content.add_child(true_ending_counter)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(bottom_spacer)

	var actions := HBoxContainer.new()
	actions.name = "TrueEndingActions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)

	true_ending_skip_button = _make_pause_button("略過  /  SKIP", Callable(self, "_skip_true_ending"))
	true_ending_skip_button.name = "TrueEndingSkipButton"
	true_ending_skip_button.custom_minimum_size = Vector2(112.0, 50.0)
	true_ending_skip_button.visible = true
	actions.add_child(true_ending_skip_button)

	true_ending_continue_button = _make_pause_button("繼續  /  CONTINUE", Callable(self, "_advance_true_ending"))
	true_ending_continue_button.name = "TrueEndingContinueButton"
	true_ending_continue_button.custom_minimum_size = Vector2(156.0, 50.0)
	actions.add_child(true_ending_continue_button)

	var footer := Label.new()
	footer.text = "原始證據已封存  /  EVIDENCE PRESERVED"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_color_override("font_color", Color(0.42, 0.53, 0.50))
	footer.add_theme_font_size_override("font_size", 10)
	content.add_child(footer)


func _start_true_ending_sequence() -> void:
	if not is_instance_valid(true_ending_overlay):
		_build_true_ending_overlay()
	true_ending_step = 0
	true_ending_active = true
	true_ending_overlay.visible = true
	if is_instance_valid(end_label):
		end_label.visible = false
	_refresh_true_ending_page()


func _refresh_true_ending_page() -> void:
	if not is_instance_valid(true_ending_header) or not is_instance_valid(true_ending_message):
		return
	match true_ending_step:
		0:
			true_ending_header.text = "INCOMING TRANSMISSION  /  RESEARCH DIRECTOR"
			true_ending_message.text = "「如果你正在聽這段訊息，代表四份紀錄已經重新拼合。\n我沒能阻止封鎖，但你至少找到了事件真正的起點。」"
			true_ending_counter.text = "DIRECTOR'S LAST MESSAGE  ·  01 / 04"
		1:
			true_ending_header.text = "THE OMEGA PROJECT"
			true_ending_message.text = "「Ω 培養計畫早於零號病患被發現。\n病患不是感染源頭；那份最初的通報，早已被寫進另一個故事裡。」"
			true_ending_counter.text = "DIRECTOR'S LAST MESSAGE  ·  02 / 04"
		2:
			true_ending_header.text = "PLATFORM FOUR"
			true_ending_message.text = "「第四月台的改道與最終撤離授權，都出自同一條指令鏈。\n不要再把它們當成事故中的巧合。」"
			true_ending_counter.text = "DIRECTOR'S LAST MESSAGE  ·  03 / 04"
		3:
			true_ending_header.text = "THE LAST INSTRUCTION"
			true_ending_message.text = "「把原始紀錄送往公開頻道。\n只要真相還在，就沒有人能替這場災難寫下唯一版本。」"
			true_ending_counter.text = "DIRECTOR'S LAST MESSAGE  ·  04 / 04"
		_:
			true_ending_header.text = "THE LAST RECORD  /  END CREDITS"
			true_ending_message.text = "封鎖區：零號病房\n\n故事與遊戲設計：封鎖區開發小組\n特別感謝：每一位找回四份機密紀錄的倖存者\n\nTHE END\nSIGNAL TRANSMITTED"
			true_ending_counter.text = "CAMPAIGN ARCHIVE  ·  FINAL CREDIT ROLL"
	var scale := clampf(minf(get_viewport_rect().size.x / 960.0, get_viewport_rect().size.y / 640.0), 0.72, 1.0)
	true_ending_header.add_theme_font_size_override("font_size", maxi(14, roundi(20.0 * scale)))
	true_ending_message.add_theme_font_size_override("font_size", maxi(15, roundi(19.0 * scale)))
	true_ending_counter.add_theme_font_size_override("font_size", maxi(10, roundi(12.0 * scale)))
	var showing_credits := true_ending_step >= 4
	true_ending_skip_button.visible = not showing_credits
	true_ending_continue_button.text = "返回結局  /  CLOSE" if showing_credits else "繼續  /  CONTINUE"


func _advance_true_ending() -> void:
	if not true_ending_active:
		return
	if true_ending_step >= 4:
		_close_true_ending_sequence()
		return
	true_ending_step += 1
	_refresh_true_ending_page()


func _skip_true_ending() -> void:
	if not true_ending_active:
		return
	true_ending_step = 4
	_refresh_true_ending_page()


func _close_true_ending_sequence() -> void:
	true_ending_active = false
	if is_instance_valid(true_ending_overlay):
		true_ending_overlay.visible = false
	if is_instance_valid(end_label):
		end_label.visible = true
	if is_instance_valid(campaign_menu_button):
		campaign_menu_button.visible = true


func _draw() -> void:
	var viewport_size := get_viewport_rect().size
	var s := responsive_scale
	var joystick_center := Vector2(128.0 * s, viewport_size.y - 132.0 * s)
	var fire_center := Vector2(viewport_size.x - 105.0 * s, viewport_size.y - 112.0 * s)
	var reload_center := Vector2(viewport_size.x - 232.0 * s, viewport_size.y - 91.0 * s)
	var interact_center := Vector2(viewport_size.x - 359.0 * s, viewport_size.y - 91.0 * s)
	var weapon_center := Vector2(viewport_size.x - 232.0 * s, viewport_size.y - 202.0 * s)
	var jump_center := Vector2(viewport_size.x - 105.0 * s, viewport_size.y - 252.0 * s)
	var crouch_center := Vector2(viewport_size.x - 359.0 * s, viewport_size.y - 202.0 * s)
	var dodge_center := Vector2(viewport_size.x - 232.0 * s, viewport_size.y - 308.0 * s)
	var center := viewport_size * 0.5
	draw_arc(center, 10.0 * s, 0.0, TAU, 24, Color(0.9, 0.92, 0.86, 0.82), 1.5 * s)
	draw_line(center + Vector2(-17, 0) * s, center + Vector2(-7, 0) * s, Color(0.9, 0.92, 0.86, 0.82), 1.5 * s)
	draw_line(center + Vector2(7, 0) * s, center + Vector2(17, 0) * s, Color(0.9, 0.92, 0.86, 0.82), 1.5 * s)
	draw_line(center + Vector2(0, -17) * s, center + Vector2(0, -7) * s, Color(0.9, 0.92, 0.86, 0.82), 1.5 * s)
	draw_line(center + Vector2(0, 7) * s, center + Vector2(0, 17) * s, Color(0.9, 0.92, 0.86, 0.82), 1.5 * s)
	if hit_marker_timer > 0.0:
		var alpha := clampf(hit_marker_timer / 0.24, 0.0, 1.0)
		var marker_color := Color(1.0, 0.78, 0.20, alpha) if hit_marker_headshot else Color(1.0, 0.30, 0.22, alpha)
		for marker_offset in [Vector2(-14, -14), Vector2(14, -14), Vector2(-14, 14), Vector2(14, 14)]:
			var scaled_offset: Vector2 = marker_offset * s
			var inward := Vector2(5.0 if marker_offset.x < 0.0 else -5.0, 5.0 if marker_offset.y < 0.0 else -5.0) * s
			draw_line(center + scaled_offset, center + scaled_offset + inward, marker_color, 2.8 * s)
	if not touch_input_layout:
		return
	draw_circle(joystick_center, 78.0 * s, Color(0.05, 0.07, 0.07, 0.32))
	draw_arc(joystick_center, 78.0 * s, 0.0, TAU, 48, Color(0.8, 0.86, 0.82, 0.48), 2.0 * s)
	draw_circle(joystick_center + joystick_vector * 45.0 * s, 32.0 * s, Color(0.72, 0.79, 0.75, 0.42))
	draw_circle(weapon_center, 38.0 * s, Color(0.16, 0.24, 0.20, 0.78))
	draw_arc(weapon_center, 38.0 * s, 0.0, TAU, 40, Color(0.78, 0.88, 0.68, 0.9), 2.0 * s)
	draw_string(ThemeDB.fallback_font, weapon_center + Vector2(-22, 6) * s, "SWAP", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(9, roundi(14.0 * s)), Color.WHITE)
	draw_circle(fire_center, 62.0 * s, Color(0.47, 0.12, 0.09, 0.62))
	draw_arc(fire_center, 62.0 * s, 0.0, TAU, 48, Color(1.0, 0.78, 0.65, 0.86), 2.5 * s)
	draw_string(ThemeDB.fallback_font, fire_center + Vector2(-24, 7) * s, "FIRE", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, roundi(18.0 * s)), Color.WHITE)
	draw_circle(reload_center, 43.0 * s, Color(0.10, 0.15, 0.16, 0.68))
	draw_arc(reload_center, 43.0 * s, 0.0, TAU, 48, Color(0.75, 0.85, 0.82, 0.84), 2.0 * s)
	draw_string(ThemeDB.fallback_font, reload_center + Vector2(-7, 7) * s, "R", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(12, roundi(22.0 * s)), Color.WHITE)
	draw_circle(interact_center, 43.0 * s, Color(0.34, 0.27, 0.10, 0.72))
	draw_arc(interact_center, 43.0 * s, 0.0, TAU, 48, Color(1.0, 0.82, 0.42, 0.9), 2.0 * s)
	draw_string(ThemeDB.fallback_font, interact_center + Vector2(-17, 6) * s, "USE", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, roundi(17.0 * s)), Color.WHITE)
	draw_circle(jump_center, 39.0 * s, Color(0.12, 0.30, 0.34, 0.78))
	draw_arc(jump_center, 39.0 * s, 0.0, TAU, 40, Color(0.48, 0.88, 0.90, 0.92), 2.0 * s)
	draw_string(ThemeDB.fallback_font, jump_center + Vector2(-22, 6) * s, "JUMP", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, roundi(15.0 * s)), Color.WHITE)
	var dodge_state := _get_dodge_display_state()
	var dodge_remaining := float(dodge_state.get("remaining", 0.0))
	var dodge_cooldown_ratio := clampf(float(dodge_state.get("ratio", 0.0)), 0.0, 1.0)
	var dodge_active := bool(dodge_state.get("active", false))
	var dodge_ready := bool(dodge_state.get("ready", false))
	var dodge_background := Color(0.30, 0.18, 0.10, 0.84) if dodge_ready else Color(0.12, 0.14, 0.13, 0.86)
	var dodge_ring_color := Color(0.48, 0.92, 0.70, 0.96) if dodge_ready else (Color(1.0, 0.78, 0.42, 0.96) if dodge_active else Color(0.72, 0.63, 0.44, 0.90))
	draw_circle(dodge_center, 36.0 * s, dodge_background)
	draw_arc(dodge_center, 36.0 * s, 0.0, TAU, 40, Color(0.56, 0.62, 0.57, 0.48), 2.0 * s)
	if dodge_ready or dodge_active:
		draw_arc(dodge_center, 36.0 * s, 0.0, TAU, 40, dodge_ring_color, 2.8 * s)
	elif dodge_cooldown_ratio < 1.0:
		var recharge_progress := 1.0 - dodge_cooldown_ratio
		draw_arc(dodge_center, 36.0 * s, -PI * 0.5, -PI * 0.5 + TAU * recharge_progress, 40, dodge_ring_color, 2.8 * s)
	draw_string(ThemeDB.fallback_font, dodge_center + Vector2(-25, 6) * s, "DODGE", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(9, roundi(14.0 * s)), Color.WHITE)
	var dodge_status_text := "DASH" if dodge_active else ("READY" if dodge_ready else "%.1fs" % dodge_remaining)
	var dodge_status_color := Color(0.55, 1.0, 0.76) if dodge_ready else (Color(1.0, 0.84, 0.52) if dodge_active else Color(0.92, 0.82, 0.64))
	draw_string(ThemeDB.fallback_font, dodge_center + Vector2(-39, 53) * s, dodge_status_text, HORIZONTAL_ALIGNMENT_CENTER, 78.0 * s, maxi(8, roundi(10.0 * s)), dodge_status_color)
	draw_circle(crouch_center, 39.0 * s, Color(0.24, 0.25, 0.18, 0.80))
	draw_arc(crouch_center, 39.0 * s, 0.0, TAU, 40, Color(0.88, 0.78, 0.45, 0.92), 2.0 * s)
	draw_string(ThemeDB.fallback_font, crouch_center + Vector2(-29, 6) * s, "CROUCH", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(9, roundi(13.0 * s)), Color.WHITE)
