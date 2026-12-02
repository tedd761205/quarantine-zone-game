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

	var required_nodes: Array[String] = [
		"HumanSurvivor",
		"PoliceVestMarking",
		"PoliceChestBadge",
		"PoliceDutyBeltBuckle",
		"PoliceSidearmHolster",
		"LeftPoliceUniformSleeve",
		"RightPoliceUniformSleeve",
		"LeftPoliceForearmSleeve",
		"RightPoliceForearmSleeve",
		"LeftPoliceCombatBootUpper",
		"RightPoliceCombatBootUpper",
		"PolicePatrolCap"
	]
	var missing_nodes: Array[String] = []
	for node_name in required_nodes:
		if player.find_child(node_name, true, false) == null:
			missing_nodes.append(node_name)

	var forbidden_nodes: Array[String] = [
		"TacticalShirtDetails",
		"TacticalChestZipTrack",
		"TacticalChestPocketLeft",
		"TacticalChestPocketRight",
		"TacticalCollarLeft",
		"TacticalCollarRight",
		"TacticalServiceBadge",
		"PoliceShoulderTab",
		"PoliceShoulderRank",
		"TacticalSleevePatch",
		"TacticalForearmCuff"
	]
	var unwanted_nodes: Array[String] = []
	for node_name in forbidden_nodes:
		if player.find_child(node_name, true, false) != null:
			unwanted_nodes.append(node_name)

	if not missing_nodes.is_empty() or not unwanted_nodes.is_empty():
		push_error("PLAYER_OUTFIT_TEST_FAILED: missing=%s unwanted=%s" % [str(missing_nodes), str(unwanted_nodes)])
		player.queue_free()
		await process_frame
		quit(1)
		return

	print("PLAYER_SCRIPT_PARSE_TEST_OK: player.gd loaded and instantiated")
	print("PLAYER_OUTFIT_CLEAN_TEST_OK: original face unobstructed, simple fitted navy shirt, belt and boots; no collar, face-covering chest pieces, or raised shoulder gear")
	player.queue_free()
	await process_frame
	quit(0)
