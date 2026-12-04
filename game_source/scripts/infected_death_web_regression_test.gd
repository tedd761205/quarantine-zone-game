extends SceneTree

func _initialize() -> void:
	call_deferred("_run_death_callback_regression")

func _run_death_callback_regression() -> void:
	var infected_script := load("res://scripts/infected.gd") as GDScript
	if infected_script == null or not infected_script.can_instantiate():
		push_error("INFECTED_DEATH_CALLBACK_TEST_FAILED: infected.gd did not compile")
		quit(1)
		return

	var enemy_node := CharacterBody3D.new()
	enemy_node.name = "WebDeathCallbackRegression"
	enemy_node.set_script(infected_script)
	root.add_child(enemy_node)
	await process_frame
	enemy_node.set_physics_process(false)

	var infected := enemy_node as QZInfected
	if not is_instance_valid(infected):
		push_error("INFECTED_DEATH_CALLBACK_TEST_FAILED: QZInfected typed cast failed")
		quit(1)
		return

	var initial_health := infected.health
	infected.take_hit(initial_health + 10, true)
	if not infected.is_dying or infected.health > 0:
		push_error("INFECTED_DEATH_CALLBACK_TEST_FAILED: lethal headshot did not enter the death flow")
		infected.queue_free()
		await process_frame
		quit(1)
		return

	await create_timer(0.95).timeout
	await process_frame
	if is_instance_valid(infected):
		push_error("INFECTED_DEATH_CALLBACK_TEST_FAILED: death tween callback did not free the infected")
		infected.queue_free()
		await process_frame
		quit(1)
		return

	print("INFECTED_DEATH_CALLBACK_TEST_OK: typed class, lethal headshot, callout tween and death tween callbacks")
	quit(0)
