extends CharacterBody3D

@export var move_speed: float = 4.2
@export var health: int = 100
@export var ammo: int = 12
@export var reserve_ammo: int = 36

var game_manager: Node
var gravity: float = 9.8
var fire_cooldown: float = 0.0
var is_reloading: bool = false

func _ready() -> void:
	add_to_group("player")
	_add_character_visuals()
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

	# Read both axes independently. This keeps diagonal WASD input reliable
	# in browsers, while still supporting the virtual joystick action strengths.
	var horizontal := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var vertical := Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")

	# Explicit physical-key fallback for desktop browsers that report key
	# presses before their mapped InputEvent reaches the action system.
	var keyboard_x := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_A):
		keyboard_x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_D):
		keyboard_x += 1.0
	if keyboard_x != 0.0:
		horizontal = keyboard_x

	var keyboard_y := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_W):
		keyboard_y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_S):
		keyboard_y += 1.0
	if keyboard_y != 0.0:
		vertical = keyboard_y

	var input_vector := Vector2(horizontal, vertical)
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

	var gun := MeshInstance3D.new()
	var gun_mesh := BoxMesh.new()
	gun_mesh.size = Vector3(0.14, 0.13, 0.52)
	gun.mesh = gun_mesh
	gun.position = Vector3(0.28, 1.22, -0.34)
	var gun_material := StandardMaterial3D.new()
	gun_material.albedo_color = Color(0.055, 0.06, 0.065)
	gun.material_override = gun_material
	add_child(gun)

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
		var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_direction * 24.0)
		query.exclude = [get_rid()]
		query.collision_mask = 1
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var collider := hit.get("collider") as Node
			if collider != null and collider.is_in_group("infected"):
				collider.call("take_hit", 1)
	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")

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
