extends SceneTree

func _initialize() -> void:
	call_deferred("_run_chapter_flow_test")

func _run_chapter_flow_test() -> void:
	var packed_scene := load("res://main.tscn") as PackedScene
	if packed_scene == null:
		push_error("CHAPTER TEST FAILED: main scene could not be loaded")
		quit(1)
		return

	var game := packed_scene.instantiate()
	root.add_child(game)
	await process_frame

	var player := game.get("player") as CharacterBody3D
	if not is_instance_valid(player):
		push_error("CHAPTER TEST FAILED: player was not spawned")
		quit(1)
		return

	# Pick up the access card in Triage.
	player.global_position = Vector3(-9.4, 0.05, 6.7)
	game.call("request_interact")
	if not bool(game.get("has_access_card")):
		push_error("CHAPTER TEST FAILED: access card interaction did not advance")
		quit(1)
		return
	var records_gate := game.get("records_gate") as StaticBody3D
	if not is_instance_valid(records_gate) or not bool(records_gate.get_meta("opened", false)):
		push_error("CHAPTER TEST FAILED: records security gate did not open")
		quit(1)
		return

	# Retrieve the fuse in Records, then install it in Generator.
	player.global_position = Vector3(9.6, 0.05, 6.4)
	game.call("request_interact")
	if not bool(game.get("has_emergency_fuse")):
		push_error("CHAPTER TEST FAILED: emergency fuse was not collected")
		quit(1)
		return

	player.global_position = Vector3(-8.4, 0.05, -7.7)
	game.call("request_interact")
	if not bool(game.get("generator_active")) or bool(game.get("has_emergency_fuse")):
		push_error("CHAPTER TEST FAILED: generator did not consume fuse and activate")
		quit(1)
		return

	# Simulate the six infected being cleared and verify the extraction shutter.
	for index in range(6):
		game.call("on_infected_killed")
	var exit_gate := game.get("exit_gate") as StaticBody3D
	if int(game.get("remaining_infected")) != 0 or not is_instance_valid(exit_gate) or not bool(exit_gate.get_meta("opened", false)):
		push_error("CHAPTER TEST FAILED: exit shutter did not open after all objectives")
		quit(1)
		return

	print("CHAPTER_FLOW_TEST_OK: access card -> fuse -> generator -> clear ward -> exit")
	game.queue_free()
	await process_frame
	quit(0)
