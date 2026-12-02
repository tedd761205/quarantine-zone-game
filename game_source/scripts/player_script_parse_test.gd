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

	var body_mesh := player.find_child("char1", true, false) as MeshInstance3D
	var uniform_material := body_mesh.get_active_material(0) as ShaderMaterial if is_instance_valid(body_mesh) else null
	var shader_code := uniform_material.shader.code if is_instance_valid(uniform_material) and is_instance_valid(uniform_material.shader) else ""
	var required_shader_terms: Array[String] = [
		"upper_uniform_skin_weight",
		"spine_bind",
		"spine01_bind",
		"spine02_bind",
		"left_shoulder_bind",
		"right_shoulder_bind",
		"left_arm_bind",
		"right_arm_bind"
	]
	var missing_shader_terms: Array[String] = []
	for term in required_shader_terms:
		if not shader_code.contains(term):
			missing_shader_terms.append(term)
	var unsafe_texture_heuristic := shader_code.contains("fabric_mask") or shader_code.contains("neutral_fabric") or shader_code.contains("saturation")
	var head_or_neck_recolor_bind := shader_code.contains("head_bind") or shader_code.contains("neck_bind")
	if not missing_shader_terms.is_empty() or unsafe_texture_heuristic or head_or_neck_recolor_bind:
		push_error("PLAYER_FACE_COLOR_TEST_FAILED: missing_shader_terms=%s broad_texture_heuristic=%s head_or_neck_bind=%s" % [str(missing_shader_terms), str(unsafe_texture_heuristic), str(head_or_neck_recolor_bind)])
		player.queue_free()
		await process_frame
		quit(1)
		return

	print("PLAYER_SCRIPT_PARSE_TEST_OK: player.gd loaded and instantiated")
	print("PLAYER_OUTFIT_CLEAN_TEST_OK: face mask/chest attachments absent; shirt recolor uses torso/shoulder/upper-arm bone weights only")
	print("PLAYER_FACE_COLOR_TEST_OK: shader excludes neck and head; broad hue/luminance fabric heuristic removed")
	player.queue_free()
	await process_frame
	quit(0)
