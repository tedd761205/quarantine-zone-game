extends SceneTree

func _initialize() -> void:
	call_deferred("_inspect_character_model")

func _inspect_character_model() -> void:
	var model_path := "res://assets/player_base.glb"
	if not ResourceLoader.exists(model_path):
		push_error("PLAYER_MODEL_TEST_FAILED: GLB asset is missing at " + model_path)
		quit(1)
		return

	var packed_model := load(model_path) as PackedScene
	if packed_model == null:
		push_error("PLAYER_MODEL_TEST_FAILED: Godot did not import the GLB as a PackedScene")
		quit(1)
		return

	var model := packed_model.instantiate()
	root.add_child(model)
	await process_frame

	var skeleton_count := 0
	var animation_player_count := 0
	var mesh_count := 0
	var animation_names: Array[String] = []
	_walk_model(model, 0, {
		"skeletons": skeleton_count,
		"animation_players": animation_player_count,
		"meshes": mesh_count,
		"animations": animation_names
	})

	if int(_scan_result["skeletons"]) < 1 or int(_scan_result["meshes"]) < 1:
		push_error("PLAYER_MODEL_TEST_FAILED: imported GLB has no skinned skeleton or visible mesh")
		quit(1)
		return

	print("PLAYER_MODEL_TEST_OK: skeletons=%d meshes=%d animation_players=%d animations=%s" % [
		int(_scan_result["skeletons"]),
		int(_scan_result["meshes"]),
		int(_scan_result["animation_players"]),
		", ".join(_scan_result["animations"])
	])
	model.queue_free()
	await process_frame
	quit(0)

var _scan_result: Dictionary = {
	"skeletons": 0,
	"animation_players": 0,
	"meshes": 0,
	"animations": []
}

func _walk_model(node: Node, depth: int, _unused: Dictionary) -> void:
	if node is Skeleton3D:
		_scan_result["skeletons"] = int(_scan_result["skeletons"]) + 1
		var skeleton := node as Skeleton3D
		print("PLAYER_MODEL_SKELETON: ", skeleton.get_path(), " bones=", skeleton.get_bone_count())
		for bone_index in range(skeleton.get_bone_count()):
			var bone_name := skeleton.get_bone_name(bone_index)
			print("PLAYER_MODEL_BONE: ", bone_name)
			if bone_name in ["Hips", "Spine", "Spine01", "Spine02", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot", "Head"]:
				print("PLAYER_MODEL_BONE_REST: ", bone_name, " ", skeleton.get_bone_rest(bone_index))
				print("PLAYER_MODEL_BONE_POSE: ", bone_name, " ", skeleton.get_bone_pose(bone_index))
	if node is AnimationPlayer:
		_scan_result["animation_players"] = int(_scan_result["animation_players"]) + 1
		var animation_player := node as AnimationPlayer
		for animation_name in animation_player.get_animation_list():
			_scan_result["animations"].append(String(animation_name))
			var clip := animation_player.get_animation(animation_name)
			print("PLAYER_MODEL_ANIMATION_DETAIL: name=%s length=%.3f loop=%s tracks=%d" % [String(animation_name), clip.length, str(clip.loop_mode), clip.get_track_count()])
			for track_index in range(clip.get_track_count()):
				var track_path := str(clip.track_get_path(track_index))
				if ":Hips" in track_path:
					var key_count := clip.track_get_key_count(track_index)
					var first_value = clip.track_get_key_value(track_index, 0) if key_count > 0 else null
					var last_value = clip.track_get_key_value(track_index, key_count - 1) if key_count > 0 else null
					print("PLAYER_MODEL_HIPS_TRACK: name=%s path=%s type=%s first=%s last=%s" % [String(animation_name), track_path, str(clip.track_get_type(track_index)), str(first_value), str(last_value)])
	if node is MeshInstance3D:
		_scan_result["meshes"] = int(_scan_result["meshes"]) + 1
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			print("PLAYER_MODEL_MESH: ", mesh_instance.get_path(), " surfaces=", mesh_instance.mesh.get_surface_count())
	print("PLAYER_MODEL_NODE: ", "  ".repeat(depth), node.name, " <", node.get_class(), ">")
	for child in node.get_children():
		_walk_model(child, depth + 1, {})
