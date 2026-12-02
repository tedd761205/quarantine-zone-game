extends SceneTree

func _initialize() -> void:
	call_deferred("_check_player_script")

func _check_player_script() -> void:
	var player_script := load("res://scripts/player.gd")
	if player_script == null or not (player_script as GDScript).can_instantiate():
		push_error("PLAYER_SCRIPT_PARSE_TEST_FAILED: player.gd could not be loaded")
		quit(1)
		return

	var player := CharacterBody3D.new()
	player.name = "OutfitTestPlayer"
	player.set_script(player_script)
	root.add_child(player)
	player.set_physics_process(false)
	await process_frame
	await process_frame

	var required_outfit_nodes: Array[String] = [
		"TacticalShirtDetails",
		"TacticalChestZipTrack",
		"TacticalChestPocketLeft",
		"TacticalChestPocketRight",
		"TacticalCollarLeft",
		"TacticalCollarRight",
		"TacticalServiceBadge",
		"LeftTacticalSleevePatch",
		"RightTacticalSleevePatch",
		"LeftTacticalForearmCuff",
		"RightTacticalForearmCuff",
		"LeftPoliceCombatBootUpper",
		"RightPoliceCombatBootUpper"
	]
	var missing_nodes: Array[String] = []
	for node_name in required_outfit_nodes:
		if player.find_child(node_name, true, false) == null:
			missing_nodes.append(node_name)

	var old_shoulder_gear_found := player.find_child("PoliceShoulderTab", true, false) != null
	if not missing_nodes.is_empty() or old_shoulder_gear_found:
		push_error("PLAYER_OUTFIT_TEST_FAILED: missing=%s old_shoulder_gear=%s" % [str(missing_nodes), str(old_shoulder_gear_found)])
		player.queue_free()
		await process_frame
		quit(1)
		return

	print("PLAYER_SCRIPT_PARSE_TEST_OK: player.gd loaded and instantiated")
	print("PLAYER_OUTFIT_STYLE_TEST_OK: fitted navy uniform details, chest zip/pockets, slim sleeve patches and boots present; bulky shoulder tabs absent")
	player.queue_free()
	await process_frame
	quit(0)
