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

	var lod_surface_count := 0
	var lod_level_count := 0
	var lod_reduced_surface_count := 0
	var base_triangle_count := 0
	var lowest_lod_triangle_count := 0
	for mesh_node in meshes:
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			# Use the Mesh length accessors instead of copying full vertex/index
			# arrays into GDScript; this keeps the import regression test lightweight.
			var base_element_count: int = mesh_instance.mesh.surface_get_array_index_len(surface_index)
			if base_element_count == 0:
				base_element_count = mesh_instance.mesh.surface_get_array_len(surface_index)
			var lods: Dictionary = mesh_instance.mesh.surface_get_lods(surface_index)
			if lods.is_empty():
				continue
			lod_surface_count += 1
			lod_level_count += lods.size()
			var smallest_lod_element_count: int = base_element_count
			for lod_key in lods.keys():
				var lod_indices: PackedInt32Array = lods[lod_key]
				if not lod_indices.is_empty():
					smallest_lod_element_count = mini(smallest_lod_element_count, lod_indices.size())
			if base_element_count >= 3 and smallest_lod_element_count < base_element_count:
				lod_reduced_surface_count += 1
				base_triangle_count += int(base_element_count / 3)
				lowest_lod_triangle_count += int(smallest_lod_element_count / 3)

	if lod_surface_count == 0 or lod_reduced_surface_count == 0:
		push_error("ZOMBIE_MODEL_LOD_TEST_FAILED: imported GLB has no usable reduced-detail LOD surfaces (surfaces=%d levels=%d)" % [
			lod_surface_count, lod_level_count
		])
		instance.queue_free()
		quit(1)
		return

	var lod_reduction_percent := 100.0 * (1.0 - float(lowest_lod_triangle_count) / maxf(1.0, float(base_triangle_count)))
	print("ZOMBIE_MODEL_LOD_OK: surfaces=%d levels=%d base_triangles=%d lowest_lod_triangles=%d reduction=%.1f%%" % [
		lod_surface_count, lod_level_count, base_triangle_count, lowest_lod_triangle_count, lod_reduction_percent
	])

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
