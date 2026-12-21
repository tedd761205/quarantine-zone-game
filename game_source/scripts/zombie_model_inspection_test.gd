extends SceneTree

func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var model_path := "res://assets/enemies/zombie-walker.glb"
	var packed_scene := load(model_path) as PackedScene
	if packed_scene == null:
		push_error("ZOMBIE_MODEL_IMPORT_TEST_FAILED: GLB did not import as a PackedScene")
		quit(1)
		return

	var instance := packed_scene.instantiate() as Node3D
	if instance == null:
		push_error("ZOMBIE_MODEL_IMPORT_TEST_FAILED: imported root is not Node3D")
		quit(1)
		return
	root.add_child(instance)
	await process_frame

	var meshes := instance.find_children("*", "MeshInstance3D", true, false)
	var skeleton_nodes := instance.find_children("*", "Skeleton3D", true, false)
	var animation_nodes := instance.find_children("*", "AnimationPlayer", true, false)
	if meshes.is_empty() or skeleton_nodes.is_empty() or animation_nodes.is_empty():
		push_error("ZOMBIE_MODEL_IMPORT_TEST_FAILED: meshes=%d skeletons=%d animation_players=%d" % [
			meshes.size(), skeleton_nodes.size(), animation_nodes.size()
		])
		instance.queue_free()
		quit(1)
		return

	# Validate LOD configuration without copying or expanding mesh arrays in CI.
	# The player GLB is intentionally imported without generated LODs because its
	# skinned face was damaged by decimation; that exception must stay per-asset.
	var player_source: String = FileAccess.get_file_as_string("res://scripts/player.gd")
	var infected_source: String = FileAccess.get_file_as_string("res://scripts/infected.gd")
	var player_import_path := "res://assets/player_base.glb.import"
	var zombie_import_path := "res://assets/enemies/zombie-walker.glb.import"
	if not FileAccess.file_exists(player_import_path) or not FileAccess.file_exists(zombie_import_path):
		push_error("ZOMBIE_MODEL_LOD_POLICY_TEST_FAILED: one or more GLB import settings files are missing")
		instance.queue_free()
		quit(1)
		return

	var player_import_settings: String = FileAccess.get_file_as_string(player_import_path)
	var zombie_import_settings: String = FileAccess.get_file_as_string(zombie_import_path)
	if not player_import_settings.contains("meshes/generate_lods=false"):
		push_error("ZOMBIE_MODEL_LOD_POLICY_TEST_FAILED: survivor GLB must keep automatic LOD disabled")
		instance.queue_free()
		quit(1)
		return
	if zombie_import_settings.contains("meshes/generate_lods=false"):
		push_error("ZOMBIE_MODEL_LOD_POLICY_TEST_FAILED: infected GLB must allow automatic LOD generation")
		instance.queue_free()
		quit(1)
		return
	if not player_source.contains("get_tree().root.mesh_lod_threshold = 1.0") or player_source.contains("get_tree().root.mesh_lod_threshold = 0.0"):
		push_error("ZOMBIE_MODEL_LOD_POLICY_TEST_FAILED: viewport LOD threshold must remain at the default 1.0")
		instance.queue_free()
		quit(1)
		return
	if not infected_source.contains("mesh_instance.lod_bias = 1.0") or infected_source.contains("mesh_instance.lod_bias = 1000000.0"):
		push_error("ZOMBIE_MODEL_LOD_POLICY_TEST_FAILED: infected meshes must use the default LOD bias")
		instance.queue_free()
		quit(1)
		return

	print("ZOMBIE_MODEL_LOD_POLICY_OK: survivor LOD disabled per asset; infected GLB automatic LOD enabled; viewport threshold=1.0; infected bias=1.0")

	var bone_count := 0
	for skeleton_node in skeleton_nodes:
		bone_count = maxi(bone_count, (skeleton_node as Skeleton3D).get_bone_count())
	var animation_player := animation_nodes[0] as AnimationPlayer
	var animation_names := animation_player.get_animation_list()
	var required_animations := ["Idle", "Walk", "Run", "Attack", "Bite", "Hit", "Death", "Scream"]
	var missing_animations: Array[String] = []
	for animation_name in required_animations:
		if not animation_player.has_animation(animation_name):
			missing_animations.append(animation_name)

	if bone_count < 50 or not missing_animations.is_empty():
		push_error("ZOMBIE_MODEL_IMPORT_TEST_FAILED: bones=%d animations=%s missing=%s" % [
			bone_count, ",".join(animation_names), ",".join(missing_animations)
		])
		instance.queue_free()
		quit(1)
		return

	print("ZOMBIE_MODEL_IMPORT_OK: meshes=%d bones=%d animations=%s" % [
		meshes.size(), bone_count, ",".join(animation_names)
	])
	instance.queue_free()
	await process_frame
	quit(0)
