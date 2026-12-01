extends CharacterBody3D

@export var move_speed: float = 4.2
@export var health: int = 100
@export var ammo: int = 6
@export var reserve_ammo: int = 24

var game_manager: Node
var gravity: float = 9.8
var fire_cooldown: float = 0.0
var is_reloading: bool = false
var gun_visual: Node3D
var pump_handle: MeshInstance3D
var shot_sound_stream: AudioStreamWAV
var hit_sound_stream: AudioStreamWAV
var character_root: Node3D
var head_pivot: Node3D
var left_arm_pivot: Node3D
var right_arm_pivot: Node3D
var left_leg_pivot: Node3D
var right_leg_pivot: Node3D
var walk_phase: float = 0.0

func _ready() -> void:
	add_to_group("player")
	_add_character_visuals()
	shot_sound_stream = _make_procedural_sound(false)
	hit_sound_stream = _make_procedural_sound(true)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)
	collision_layer = 1
	collision_mask = 1

func _physics_process(delta: float) -> void:
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	# Virtual controls continue to use InputMap. Desktop WASD is tracked
	# from individual key-down/key-up events by the game manager so two keys
	# pressed together are never collapsed into a single axis by the browser.
	var horizontal := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var vertical := Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	var input_vector := Vector2(horizontal, vertical)
	if game_manager and game_manager.has_method("get_keyboard_move_vector"):
		var keyboard_vector: Vector2 = game_manager.call("get_keyboard_move_vector")
		if keyboard_vector.length_squared() > 0.0:
			input_vector = keyboard_vector
	if input_vector.length() > 1.0:
		input_vector = input_vector.normalized()
	var direction := Vector3(input_vector.x, 0.0, input_vector.y)
	if game_manager and game_manager.has_method("get"):
		direction = direction.rotated(Vector3.UP, float(game_manager.get("camera_yaw")))
	if direction.length() > 1.0:
		direction = direction.normalized()
	if direction.length() > 0.08:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, -direction.z), 12.0 * delta)
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed * 7.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * 7.0 * delta)
	move_and_slide()
	_animate_character(delta)
	_check_nearby_supplies()

	if Input.is_action_pressed("fire") and fire_cooldown <= 0.0 and not is_reloading:
		_fire_weapon()


func _check_nearby_supplies() -> void:
	# Player-side pickup polling is the authoritative fallback. It does not
	# depend on Area3D body_entered or the pickup node's own process callback.
	for pickup in get_tree().get_nodes_in_group("pickups"):
		if is_instance_valid(pickup) and pickup.has_method("try_collect_from_player"):
			pickup.call("try_collect_from_player", self)


func _add_character_visuals() -> void:
	character_root = Node3D.new()
	character_root.name = "SurvivorModel"
	add_child(character_root)

	# A cleaner, athletic field-survivor silhouette with a readable face,
	# short textured hair and practical hospital-response gear.
	var jacket := _character_material(Color(0.20, 0.26, 0.29), 0.88)
	var jacket_light := _character_material(Color(0.32, 0.39, 0.41), 0.9)
	var jacket_dark := _character_material(Color(0.085, 0.115, 0.135), 0.92)
	var vest := _character_material(Color(0.105, 0.15, 0.17), 0.94)
	var pants := _character_material(Color(0.18, 0.21, 0.23), 0.96)
	var boot := _character_material(Color(0.035, 0.043, 0.041), 0.82)
	var skin := _character_material(Color(0.73, 0.54, 0.43), 0.9)
	var skin_shadow := _character_material(Color(0.48, 0.30, 0.24), 0.96)
	var hair := _character_material(Color(0.035, 0.029, 0.027), 0.9)
	var hair_light := _character_material(Color(0.075, 0.055, 0.045), 0.88)
	var eye_white := _character_material(Color(0.82, 0.79, 0.70), 0.7)
	var eye_dark := _character_material(Color(0.055, 0.039, 0.031), 0.52)
	var glove := _character_material(Color(0.045, 0.055, 0.051), 0.95)
	var metal := _character_material(Color(0.32, 0.37, 0.34), 0.38, 0.62)
	var strap := _character_material(Color(0.045, 0.065, 0.057), 0.96)
	var patch := _character_material(Color(0.82, 0.29, 0.15), 0.8)

	# Legs: tapered-looking layered trousers, knee protection and boots.
	left_leg_pivot = Node3D.new()
	left_leg_pivot.position = Vector3(-0.16, 0.79, 0.0)
	character_root.add_child(left_leg_pivot)
	right_leg_pivot = Node3D.new()
	right_leg_pivot.position = Vector3(0.16, 0.79, 0.0)
	character_root.add_child(right_leg_pivot)
	for leg in [left_leg_pivot, right_leg_pivot]:
		_add_character_capsule(leg, 0.135, 0.72, Vector3(0.0, -0.19, 0.0), pants)
		_add_character_sphere(leg, Vector3(0.0, -0.31, -0.105), Vector3(0.22, 0.19, 0.075), jacket_dark)
		_add_character_box(leg, Vector3(0.235, 0.20, 0.36), Vector3(0.0, -0.52, -0.075), boot)
		_add_character_box(leg, Vector3(0.13, 0.025, 0.025), Vector3(0.0, -0.53, -0.26), metal)

	# Fitted field jacket and compact plate carrier; fewer oversized square blocks.
	_add_character_capsule(character_root, 0.30, 0.90, Vector3(0.0, 1.20, 0.0), jacket)
	_add_character_sphere(character_root, Vector3(0.0, 1.43, -0.005), Vector3(0.57, 0.31, 0.31), jacket)
	_add_character_capsule(character_root, 0.245, 0.69, Vector3(0.0, 1.20, -0.17), vest)
	_add_character_box(character_root, Vector3(0.025, 0.46, 0.025), Vector3(0.0, 1.20, -0.298), metal)
	_add_character_box(character_root, Vector3(0.145, 0.13, 0.045), Vector3(-0.145, 1.38, -0.285), jacket_light)
	_add_character_box(character_root, Vector3(0.145, 0.13, 0.045), Vector3(0.145, 1.38, -0.285), jacket_light)
	_add_character_box(character_root, Vector3(0.12, 0.08, 0.035), Vector3(-0.145, 1.18, -0.292), strap)
	_add_character_box(character_root, Vector3(0.12, 0.08, 0.035), Vector3(0.145, 1.18, -0.292), strap)
	_add_character_box(character_root, Vector3(0.60, 0.105, 0.32), Vector3(0.0, 0.84, 0.0), strap)
	_add_character_box(character_root, Vector3(0.11, 0.12, 0.10), Vector3(-0.22, 0.84, -0.18), metal)
	_add_character_box(character_root, Vector3(0.11, 0.12, 0.10), Vector3(0.22, 0.84, -0.18), metal)

	# A compact field pack and shoulder straps are visible from the follow camera.
	_add_character_capsule(character_root, 0.18, 0.66, Vector3(0.0, 1.25, 0.245), strap)
	_add_character_box(character_root, Vector3(0.34, 0.16, 0.13), Vector3(0.0, 1.50, 0.245), jacket_dark)
	_add_character_box(character_root, Vector3(0.14, 0.27, 0.06), Vector3(-0.20, 1.31, 0.10), jacket_light)
	_add_character_box(character_root, Vector3(0.14, 0.27, 0.06), Vector3(0.20, 1.31, 0.10), jacket_light)
	_add_character_box(character_root, Vector3(0.08, 0.18, 0.035), Vector3(-0.30, 1.46, -0.12), patch)
	_add_character_box(character_root, Vector3(0.08, 0.18, 0.035), Vector3(0.30, 1.46, -0.12), jacket_dark)
	var radio := _add_character_box(character_root, Vector3(0.10, 0.16, 0.075), Vector3(-0.30, 1.57, -0.04), jacket_dark)
	radio.rotation.z = -0.12
	_add_character_box(character_root, Vector3(0.018, 0.12, 0.018), Vector3(-0.30, 1.68, -0.04), metal)

	# Neck and face: jaw, ears, brows, eyes, nose and mouth are separate details.
	_add_character_capsule(character_root, 0.105, 0.25, Vector3(0.0, 1.69, 0.0), skin)
	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0.0, 1.88, -0.015)
	character_root.add_child(head_pivot)
	_add_character_sphere(head_pivot, Vector3(0.0, 0.0, 0.0), Vector3(0.19, 0.235, 0.175), skin)
	_add_character_sphere(head_pivot, Vector3(0.0, -0.075, -0.018), Vector3(0.15, 0.115, 0.145), skin)
	_add_character_sphere(head_pivot, Vector3(-0.112, -0.005, 0.0), Vector3(0.045, 0.085, 0.065), skin)
	_add_character_sphere(head_pivot, Vector3(0.112, -0.005, 0.0), Vector3(0.045, 0.085, 0.065), skin)
	_add_character_sphere(head_pivot, Vector3(-0.112, -0.005, 0.018), Vector3(0.018, 0.045, 0.025), skin_shadow)
	_add_character_sphere(head_pivot, Vector3(0.112, -0.005, 0.018), Vector3(0.018, 0.045, 0.025), skin_shadow)

	# Short side-parted hair, rather than a featureless helmet-shaped cap.
	_add_character_sphere(head_pivot, Vector3(0.0, 0.105, 0.012), Vector3(0.202, 0.105, 0.182), hair)
	_add_character_sphere(head_pivot, Vector3(-0.065, 0.145, -0.050), Vector3(0.12, 0.045, 0.105), hair_light)
	_add_character_sphere(head_pivot, Vector3(-0.098, 0.015, 0.012), Vector3(0.038, 0.12, 0.09), hair)
	_add_character_sphere(head_pivot, Vector3(0.098, 0.015, 0.012), Vector3(0.045, 0.14, 0.11), hair)
	_add_character_box(head_pivot, Vector3(0.13, 0.035, 0.045), Vector3(-0.025, 0.075, -0.085), hair)

	# Eyes sit on the forward (-Z) face, with dark irises and defined brows.
	for eye_x in [-0.066, 0.066]:
		_add_character_sphere(head_pivot, Vector3(eye_x, 0.018, -0.091), Vector3(0.035, 0.024, 0.014), eye_white)
		_add_character_sphere(head_pivot, Vector3(eye_x, 0.018, -0.103), Vector3(0.014, 0.018, 0.009), eye_dark)
		var brow := _add_character_box(head_pivot, Vector3(0.065, 0.014, 0.018), Vector3(eye_x, 0.057, -0.098), hair)
		brow.rotation.z = 0.08 if eye_x < 0.0 else -0.08
	_add_character_sphere(head_pivot, Vector3(0.0, -0.012, -0.115), Vector3(0.035, 0.045, 0.035), skin)
	_add_character_box(head_pivot, Vector3(0.052, 0.009, 0.009), Vector3(0.0, -0.078, -0.102), skin_shadow)

	# Arms: sleeves, elbows and gloves; the forward hands frame the shotgun.
	left_arm_pivot = Node3D.new()
	left_arm_pivot.position = Vector3(-0.365, 1.43, -0.005)
	character_root.add_child(left_arm_pivot)
	right_arm_pivot = Node3D.new()
	right_arm_pivot.position = Vector3(0.365, 1.43, -0.005)
	character_root.add_child(right_arm_pivot)
	for arm in [left_arm_pivot, right_arm_pivot]:
		_add_character_sphere(arm, Vector3(0.0, -0.015, 0.0), Vector3(0.205, 0.205, 0.20), jacket)
		_add_character_capsule(arm, 0.125, 0.49, Vector3(0.0, -0.23, -0.045), jacket)
		_add_character_sphere(arm, Vector3(0.0, -0.43, -0.095), Vector3(0.125, 0.13, 0.13), jacket_dark)
		_add_character_capsule(arm, 0.095, 0.39, Vector3(0.0, -0.59, -0.16), jacket_light)
		_add_character_sphere(arm, Vector3(0.0, -0.79, -0.25), Vector3(0.105, 0.09, 0.12), glove)
	_add_character_box(left_arm_pivot, Vector3(0.13, 0.095, 0.025), Vector3(0.0, -0.18, -0.155), patch)

	# Detailed pump-action shotgun with a restrained wood-and-steel finish.
	gun_visual = Node3D.new()
	gun_visual.name = "PumpShotgun"
	gun_visual.position = Vector3(0.12, 0.88, -0.34)
	character_root.add_child(gun_visual)
	var gun_metal := StandardMaterial3D.new()
	gun_metal.albedo_color = Color(0.045, 0.055, 0.058)
	gun_metal.metallic = 0.72
	gun_metal.roughness = 0.30
	var dark_metal := StandardMaterial3D.new()
	dark_metal.albedo_color = Color(0.018, 0.024, 0.026)
	dark_metal.metallic = 0.58
	dark_metal.roughness = 0.28
	var polymer := StandardMaterial3D.new()
	polymer.albedo_color = Color(0.105, 0.12, 0.105)
	polymer.roughness = 0.82
	_add_shotgun_box(Vector3(0.17, 0.16, 0.42), Vector3(0.0, 0.0, 0.0), gun_metal)
	_add_shotgun_box(Vector3(0.14, 0.15, 0.32), Vector3(0.0, -0.015, 0.34), polymer)
	_add_shotgun_box(Vector3(0.08, 0.11, 0.15), Vector3(0.0, -0.16, 0.08), dark_metal)

	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.036
	barrel_mesh.bottom_radius = 0.036
	barrel_mesh.height = 0.82
	barrel_mesh.radial_segments = 12
	barrel.mesh = barrel_mesh
	barrel.rotation.x = -PI * 0.5
	barrel.position = Vector3(0.0, 0.025, -0.58)
	barrel.material_override = dark_metal
	gun_visual.add_child(barrel)
	pump_handle = MeshInstance3D.new()
	var pump_mesh := BoxMesh.new()
	pump_mesh.size = Vector3(0.19, 0.12, 0.23)
	pump_handle.mesh = pump_mesh
	pump_handle.position = Vector3(0.0, -0.065, -0.40)
	pump_handle.material_override = polymer
	gun_visual.add_child(pump_handle)
	_add_shotgun_box(Vector3(0.06, 0.04, 0.06), Vector3(0.0, 0.085, -0.94), gun_metal)


func _character_material(color: Color, roughness: float = 0.88, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _add_character_box(parent: Node3D, size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_character_sphere(parent: Node3D, position: Vector3, scale_value: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	instance.mesh = mesh
	instance.position = position
	instance.scale = scale_value
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_character_capsule(parent: Node3D, radius: float, height: float, position: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _animate_character(delta: float) -> void:
	if not is_instance_valid(character_root):
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if horizontal_speed > 0.15:
		walk_phase += delta * 8.5
	var stride := sin(walk_phase) * minf(0.58, horizontal_speed * 0.16)
	if is_instance_valid(left_leg_pivot):
		left_leg_pivot.rotation.x = stride
	if is_instance_valid(right_leg_pivot):
		right_leg_pivot.rotation.x = -stride
	if is_instance_valid(left_arm_pivot):
		left_arm_pivot.rotation.x = -stride * 0.55
	if is_instance_valid(right_arm_pivot):
		right_arm_pivot.rotation.x = stride * 0.45
	if is_instance_valid(head_pivot):
		head_pivot.rotation.z = sin(walk_phase * 0.5) * 0.025
	character_root.position.y = absf(sin(walk_phase)) * 0.025 if horizontal_speed > 0.15 else move_toward(character_root.position.y, 0.0, delta * 0.12)

func _add_shotgun_box(size: Vector3, offset: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = offset
	part.material_override = material
	gun_visual.add_child(part)

func request_fire() -> void:
	# Explicit entry point for desktop/browser mouse clicks.
	# Mobile controls continue to use the held InputMap action.
	if fire_cooldown <= 0.0 and not is_reloading:
		_fire_weapon()


func _fire_weapon() -> void:
	fire_cooldown = 0.72
	if ammo <= 0:
		_report_reload_result("NO SHELLS — PRESS R TO RELOAD")
		return

	ammo -= 1
	var camera := get_viewport().get_camera_3d()
	if camera:
		var screen_center := get_viewport().get_visible_rect().size * 0.5
		var ray_origin := camera.project_ray_origin(screen_center)
		var aim_direction := camera.project_ray_normal(screen_center)
		var muzzle_position := gun_visual.to_global(Vector3(0.0, 0.025, -0.99))
		var center_impact := ray_origin + aim_direction * 15.0
		var damage_by_enemy: Dictionary = {}
		var enemy_targets: Dictionary = {}
		var enemy_impact_positions: Array[Vector3] = []
		var world_impact_positions: Array[Vector3] = []
		var visible_tracer_ends: Array[Vector3] = []

		# Nine pellets spread in a cone. Each enemy receives one combined hit
		# call per shot, avoiding multiple overlapping death callbacks.
		for pellet_index in range(9):
			var pellet_direction := aim_direction
			if pellet_index > 0:
				var spread_x := randf_range(-0.075, 0.075)
				var spread_y := randf_range(-0.075, 0.075)
				pellet_direction = (aim_direction + camera.global_basis.x * spread_x + camera.global_basis.y * spread_y).normalized()

			var pellet_end := ray_origin + pellet_direction * 15.0
			var query := PhysicsRayQueryParameters3D.create(ray_origin, pellet_end)
			query.exclude = [get_rid()]
			query.collision_mask = 1
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				pellet_end = hit.get("position", pellet_end)
				var collider := hit.get("collider") as Node
				if collider != null and collider.is_in_group("infected"):
					var target_id := collider.get_instance_id()
					damage_by_enemy[target_id] = int(damage_by_enemy.get(target_id, 0)) + 1
					enemy_targets[target_id] = collider
					if enemy_impact_positions.size() < 4:
						enemy_impact_positions.append(pellet_end)
				elif world_impact_positions.size() < 3:
					world_impact_positions.append(pellet_end)

			if pellet_index == 0:
				center_impact = pellet_end
			elif pellet_index in [2, 4, 6, 8]:
				visible_tracer_ends.append(pellet_end)

		for target_id in damage_by_enemy.keys():
			var target := enemy_targets[target_id] as Node
			if is_instance_valid(target):
				target.call("take_hit", int(damage_by_enemy[target_id]))

		for impact_position in enemy_impact_positions:
			_spawn_impact_flash(impact_position, true)
		for impact_position in world_impact_positions:
			_spawn_impact_flash(impact_position, false)

		_play_shot_effects(muzzle_position, center_impact)
		for tracer_end in visible_tracer_ends:
			_spawn_pellet_tracer(muzzle_position, tracer_end)
		_play_3d_sound(shot_sound_stream, muzzle_position, -2.0, 55.0)

		if not enemy_targets.is_empty() and not enemy_impact_positions.is_empty():
			_play_3d_sound(hit_sound_stream, enemy_impact_positions[0], -8.0, 24.0)

	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")


func _spawn_pellet_tracer(start_position: Vector3, end_position: Vector3) -> void:
	var distance := start_position.distance_to(end_position)
	if distance < 0.2:
		return
	var tracer := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.012, 0.012, distance)
	tracer.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.86, 0.46, 0.82)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.58, 0.16)
	material.emission_energy_multiplier = 2.6
	tracer.material_override = material
	get_tree().current_scene.add_child(tracer)
	tracer.global_position = (start_position + end_position) * 0.5
	tracer.look_at(end_position, Vector3.UP)
	var tween := create_tween()
	tween.tween_property(material, "albedo_color", Color(1.0, 0.86, 0.46, 0.0), 0.09)
	tween.finished.connect(tracer.queue_free)

func _make_procedural_sound(is_hit: bool) -> AudioStreamWAV:
	# Original, lightweight PCM effects: a sharp report for firing and a soft
	# low-frequency impact for confirmed hits. No external sound assets needed.
	var sample_rate: int = 22050
	var duration: float = 0.15 if is_hit else 0.38
	var sample_count: int = int(float(sample_rate) * duration)
	var pcm := PackedByteArray()
	pcm.resize(sample_count * 2)

	for index in range(sample_count):
		var t: float = float(index) / float(sample_rate)
		var noise: float = randf_range(-1.0, 1.0)
		var sample: float
		if is_hit:
			var hit_body: float = sin(TAU * (185.0 - 420.0 * t) * t) * 0.58
			var hit_crack: float = noise * exp(-t * 72.0) * 0.28
			sample = (hit_body + hit_crack) * exp(-t * 18.0)
		else:
			var low_body: float = (sin(TAU * 52.0 * t) * 0.72 + sin(TAU * 104.0 * t) * 0.3) * exp(-t * 10.0)
			var sharp_crack: float = noise * exp(-t * 92.0) * 0.88
			var tail: float = sin(TAU * 38.0 * t) * exp(-t * 5.5) * 0.2
			sample = low_body + sharp_crack + tail
		sample = clampf(sample, -0.92, 0.92)
		pcm.encode_s16(index * 2, roundi(sample * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = pcm
	return stream


func _play_3d_sound(stream: AudioStream, source_position: Vector3, volume: float, distance: float) -> void:
	if stream == null or not is_inside_tree():
		return
	var audio := AudioStreamPlayer3D.new()
	audio.stream = stream
	audio.volume_db = volume
	audio.max_distance = distance
	get_tree().current_scene.add_child(audio)
	audio.global_position = source_position
	audio.finished.connect(audio.queue_free)
	audio.play()

func _play_shot_effects(muzzle_position: Vector3, impact_position: Vector3) -> void:
	# Brief warm muzzle flash and a light pulse make each shot visible.
	var flash := MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.105
	flash_mesh.height = 0.21
	flash.mesh = flash_mesh
	var flash_material := StandardMaterial3D.new()
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_material.albedo_color = Color(1.0, 0.78, 0.32)
	flash_material.emission_enabled = true
	flash_material.emission = Color(1.0, 0.48, 0.08)
	flash_material.emission_energy_multiplier = 3.0
	flash.material_override = flash_material
	get_tree().current_scene.add_child(flash)
	flash.global_position = muzzle_position
	flash.scale = Vector3(1.0, 0.75, 1.45)
	var flash_tween := create_tween()
	flash_tween.tween_property(flash, "scale", Vector3.ZERO, 0.075)
	flash_tween.finished.connect(flash.queue_free)

	var muzzle_light := OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.56, 0.22)
	muzzle_light.light_energy = 2.6
	muzzle_light.omni_range = 2.8
	get_tree().current_scene.add_child(muzzle_light)
	muzzle_light.global_position = muzzle_position
	var light_tween := create_tween()
	light_tween.tween_property(muzzle_light, "light_energy", 0.0, 0.09)
	light_tween.finished.connect(muzzle_light.queue_free)

	# A short emissive streak connects the muzzle to the raycast impact.
	var shot_distance := muzzle_position.distance_to(impact_position)
	if shot_distance > 0.15:
		var tracer := MeshInstance3D.new()
		var tracer_mesh := BoxMesh.new()
		tracer_mesh.size = Vector3(0.018, 0.018, shot_distance)
		tracer.mesh = tracer_mesh
		var tracer_material := StandardMaterial3D.new()
		tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tracer_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tracer_material.albedo_color = Color(1.0, 0.88, 0.48, 0.9)
		tracer_material.emission_enabled = true
		tracer_material.emission = Color(1.0, 0.63, 0.19)
		tracer_material.emission_energy_multiplier = 2.2
		tracer.material_override = tracer_material
		get_tree().current_scene.add_child(tracer)
		tracer.global_position = (muzzle_position + impact_position) * 0.5
		tracer.look_at(impact_position, Vector3.UP)
		var tracer_tween := create_tween()
		tracer_tween.tween_property(tracer_material, "albedo_color", Color(1.0, 0.88, 0.48, 0.0), 0.085)
		tracer_tween.finished.connect(tracer.queue_free)

	# Small mechanical recoil on the visible weapon.
	if is_instance_valid(gun_visual):
		var recoil_tween := create_tween()
		recoil_tween.tween_property(gun_visual, "position", Vector3(0.12, 0.88, -0.16), 0.055)
		recoil_tween.tween_property(gun_visual, "position", Vector3(0.12, 0.88, -0.34), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if is_instance_valid(pump_handle):
		var pump_tween := create_tween()
		pump_tween.tween_property(pump_handle, "position", Vector3(0.0, -0.065, -0.24), 0.075)
		pump_tween.tween_property(pump_handle, "position", Vector3(0.0, -0.065, -0.40), 0.15)


func _spawn_impact_flash(position: Vector3, hit_enemy: bool) -> void:
	var impact := MeshInstance3D.new()
	var impact_mesh := SphereMesh.new()
	impact_mesh.radius = 0.075 if hit_enemy else 0.045
	impact_mesh.height = impact_mesh.radius * 2.0
	impact.mesh = impact_mesh
	var impact_material := StandardMaterial3D.new()
	impact_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	impact_material.albedo_color = Color(1.0, 0.24, 0.12) if hit_enemy else Color(1.0, 0.78, 0.3)
	impact_material.emission_enabled = true
	impact_material.emission = impact_material.albedo_color
	impact_material.emission_energy_multiplier = 2.5
	impact.material_override = impact_material
	get_tree().current_scene.add_child(impact)
	impact.global_position = position
	var impact_tween := create_tween()
	impact_tween.tween_property(impact, "scale", Vector3.ZERO, 0.12)
	impact_tween.finished.connect(impact.queue_free)

func reload_weapon() -> void:
	if is_reloading:
		return
	if ammo >= 6:
		_report_reload_result("TUBE FULL")
		return
	if reserve_ammo <= 0:
		_report_reload_result("NO RESERVE SHELLS")
		return

	is_reloading = true
	var loaded := 0
	while ammo < 6 and reserve_ammo > 0:
		await get_tree().create_timer(0.38).timeout
		if not is_inside_tree():
			return
		if Input.is_action_pressed("fire"):
			break
		ammo += 1
		reserve_ammo -= 1
		loaded += 1
		_report_reload_result("SHELL LOADED  %d / 6" % ammo)

	is_reloading = false
	if loaded > 0:
		_report_reload_result("RELOADED +%d SHELLS" % loaded)
	elif reserve_ammo <= 0:
		_report_reload_result("NO RESERVE SHELLS")
	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")

func _report_reload_result(message: String) -> void:
	if game_manager and game_manager.has_method("on_player_reload_feedback"):
		game_manager.call("on_player_reload_feedback", message)
	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")

func apply_supply(supply_type: String, amount: int) -> bool:
	if supply_type == "medkit":
		if health >= 100:
			_report_reload_result("HEALTH FULL")
			return false
		var recovered: int = mini(amount, 100 - health)
		health += recovered
		_report_reload_result("FIRST AID +%d HP" % recovered)
		return true
	if supply_type == "ammo":
		if reserve_ammo >= 48:
			_report_reload_result("AMMO RESERVE FULL")
			return false
		var added: int = mini(amount, 48 - reserve_ammo)
		reserve_ammo += added
		_report_reload_result("AMMO CACHE +%d" % added)
		return true
	return false

func take_damage(amount: int) -> void:
	if health <= 0:
		return
	health = maxi(0, health - amount)
	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")
	if health <= 0 and game_manager and game_manager.has_method("on_player_died"):
		game_manager.call("on_player_died")
