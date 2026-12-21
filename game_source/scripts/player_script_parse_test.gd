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
		"TacticalForearmCuff",
		"PolicePatrolCap",
		"PoliceCapBrim",
		"PoliceCapBand",
		"PoliceCapBadge"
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
	var source_material := body_mesh.mesh.surface_get_material(0) as StandardMaterial3D if is_instance_valid(body_mesh) and body_mesh.mesh != null else null
	var leg_material := body_mesh.get_surface_override_material(0) as ShaderMaterial if is_instance_valid(body_mesh) else null
	if source_material == null or source_material.albedo_texture == null or leg_material == null or leg_material.shader == null:
		push_error("PLAYER_LEG_FABRIC_TEST_FAILED: original texture or bone-weight shader is missing")
		player.queue_free()
		await process_frame
		quit(1)
		return
	var leg_shader_code: String = leg_material.shader.code
	for required_token in ["trouser_skin_weight", "left_upper_leg_bind", "left_lower_leg_bind", "right_upper_leg_bind", "right_lower_leg_bind", "BONE_INDICES", "BONE_WEIGHTS"]:
		if not leg_shader_code.contains(required_token):
			push_error("PLAYER_LEG_FABRIC_TEST_FAILED: shader is missing %s" % required_token)
			player.queue_free()
			await process_frame
			quit(1)
			return
	if leg_shader_code.contains("head_bind") or leg_shader_code.contains("neck_bind") or leg_shader_code.contains("upper_uniform_skin_weight"):
		push_error("PLAYER_FACE_ISOLATION_TEST_FAILED: leg shader must not recolor head, neck or torso")
		player.queue_free()
		await process_frame
		quit(1)
		return

	var head_accessories: Array[String] = []
	for node_name in ["PolicePatrolCap", "PoliceCapBrim", "PoliceCapBand", "PoliceCapBadge"]:
		if player.find_child(node_name, true, false) != null:
			head_accessories.append(node_name)
	if not head_accessories.is_empty():
		push_error("PLAYER_HEAD_CLEAR_TEST_FAILED: unwanted head accessories=%s" % str(head_accessories))
		player.queue_free()
		await process_frame
		quit(1)
		return

	if body_mesh.lod_bias < 1000000.0 or not is_equal_approx(root.mesh_lod_threshold, 1.0):
		push_error("PLAYER_FACE_LOD_TEST_FAILED: survivor mesh protection or default viewport LOD threshold is incorrect")
		player.queue_free()
		await process_frame
		quit(1)
		return

	var import_metadata := FileAccess.get_file_as_string("res://assets/player_base.glb.import")
	if not import_metadata.contains("meshes/generate_lods=false"):
		push_error("PLAYER_FACE_IMPORT_TEST_FAILED: automatic LOD generation is not disabled in GLB import metadata")
		player.queue_free()
		await process_frame
		quit(1)
		return

	print("PLAYER_SCRIPT_PARSE_TEST_OK: player.gd loaded and instantiated")
	print("PLAYER_LEG_FABRIC_TEST_OK: original skinned mesh recolors both thigh and shin from bone weights through the knee")
	print("PLAYER_FACE_ISOLATION_TEST_OK: leg shader excludes torso, neck and head bone weights")
	print("PLAYER_FACE_LOD_TEST_OK: survivor mesh bias remains 1000000; global viewport LOD threshold stays at 1.0")
	print("PLAYER_HEAD_CLEAR_TEST_OK: no cap, brim, badge or other head-mounted accessory remains")
	player.queue_free()
	await process_frame
	quit(0)
