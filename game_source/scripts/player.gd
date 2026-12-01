extends CharacterBody3D

@export var move_speed: float = 4.2
@export var health: int = 100
@export var ammo: int = 12
@export var reserve_ammo: int = 36

var game_manager: Node
var gravity: float = 9.8
var fire_cooldown: float = 0.0
var is_reloading: bool = false
var gun_visual: MeshInstance3D
var shot_sound_stream: AudioStreamWAV
var hit_sound_stream: AudioStreamWAV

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

	if Input.is_action_pressed("fire") and fire_cooldown <= 0.0 and not is_reloading:
		_fire_weapon()

func _add_character_visuals() -> void:
	var body_mesh := MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.36
	capsule_mesh.height = 1.8
	body_mesh.mesh = capsule_mesh
	body_mesh.position.y = 0.9
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color(0.22, 0.34, 0.36)
	body_material.roughness = 0.82
	body_mesh.material_override = body_material
	add_child(body_mesh)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.22
	head_mesh.height = 0.44
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.78, 0.0)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.48, 0.43, 0.36)
	head.material_override = skin
	add_child(head)

	gun_visual = MeshInstance3D.new()
	var gun_mesh := BoxMesh.new()
	gun_mesh.size = Vector3(0.14, 0.13, 0.52)
	gun_visual.mesh = gun_mesh
	gun_visual.position = Vector3(0.28, 1.22, -0.34)
	var gun_material := StandardMaterial3D.new()
	gun_material.albedo_color = Color(0.055, 0.06, 0.065)
	gun_visual.material_override = gun_material
	add_child(gun_visual)

func _fire_weapon() -> void:
	fire_cooldown = 0.32
	if ammo <= 0:
		if game_manager and game_manager.has_method("on_player_status_changed"):
			game_manager.call("on_player_status_changed")
		return

	ammo -= 1
	var camera := get_viewport().get_camera_3d()
	if camera:
		var screen_center := get_viewport().get_visible_rect().size * 0.5
		var ray_origin := camera.project_ray_origin(screen_center)
		var ray_direction := camera.project_ray_normal(screen_center)
		var ray_end := ray_origin + ray_direction * 24.0
		var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
		query.exclude = [get_rid()]
		query.collision_mask = 1
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		var hit_infected := false
		if not hit.is_empty():
			ray_end = hit.get("position", ray_end)
			var collider := hit.get("collider") as Node
			if collider != null and collider.is_in_group("infected"):
				hit_infected = true
				collider.call("take_hit", 1)
				_spawn_impact_flash(ray_end, true)
				_play_3d_sound(hit_sound_stream, ray_end, -9.0, 20.0)
			else:
				_spawn_impact_flash(ray_end, false)

		var muzzle_position := to_global(Vector3(0.28, 1.22, -0.62))
		_play_shot_effects(muzzle_position, ray_end)
		_play_3d_sound(shot_sound_stream, muzzle_position, -5.0, 42.0)

	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")



func _make_procedural_sound(is_hit: bool) -> AudioStreamWAV:
	# Original, lightweight PCM effects: a sharp report for firing and a soft
	# low-frequency impact for confirmed hits. No external sound assets needed.
	var sample_rate: int = 22050
	var duration: float = 0.15 if is_hit else 0.24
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
			var low_body: float = (sin(TAU * 76.0 * t) * 0.58 + sin(TAU * 148.0 * t) * 0.22) * exp(-t * 17.0)
			var sharp_crack: float = noise * exp(-t * 82.0) * 0.72
			var tail: float = sin(TAU * 54.0 * t) * exp(-t * 12.0) * 0.12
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
		recoil_tween.tween_property(gun_visual, "position", Vector3(0.28, 1.22, -0.22), 0.045)
		recoil_tween.tween_property(gun_visual, "position", Vector3(0.28, 1.22, -0.34), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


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
	if ammo >= 12:
		_report_reload_result("MAGAZINE FULL")
		return
	if reserve_ammo <= 0:
		_report_reload_result("NO RESERVE AMMO")
		return

	is_reloading = true
	var needed := 12 - ammo
	var loaded := mini(needed, reserve_ammo)
	ammo += loaded
	reserve_ammo -= loaded
	is_reloading = false
	_report_reload_result("RELOADED +%d" % loaded)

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
		if reserve_ammo >= 72:
			_report_reload_result("AMMO RESERVE FULL")
			return false
		var added: int = mini(amount, 72 - reserve_ammo)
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
