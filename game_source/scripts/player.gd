extends CharacterBody3D

func _is_browser_runtime() -> bool:
	return OS.has_feature("web") or bool(get_tree().get_meta("quarantine_force_browser_profile", false))


@export var move_speed: float = 2.8
@export var health: int = 100
@export var ammo: int = 6
@export var reserve_ammo: int = 24

var game_manager: Node
var gravity: float = 9.8
const PLAYER_CAPSULE_RADIUS := 0.36
const STANDING_CAPSULE_HEIGHT := 1.8
const CROUCH_CAPSULE_HEIGHT := 1.12
const CROUCH_SPEED_MULTIPLIER := 0.58
const CROUCH_SHOT_SPREAD_MULTIPLIER := 0.68
const JUMP_VELOCITY := 5.1
const JUMP_BUFFER_SECONDS := 0.14
const LANDING_SQUASH_DURATION := 0.16
const LANDING_SQUASH_MAX_STRENGTH := 0.085
const LOW_VAULT_LIFT := 0.98
const LOW_VAULT_FORWARD_DISTANCE := 1.65
const LOW_VAULT_PROBE_DISTANCE := 0.58
const VAULT_POSE_DURATION := 0.20
const DODGE_DURATION := 0.34
const DODGE_COOLDOWN := 1.10
const DODGE_SPEED := 6.6
const DODGE_POSE_LEAN := 0.16
var player_collision_shape: CollisionShape3D
var standing_clearance_shape: CapsuleShape3D
var is_crouching: bool = false
var jump_buffer_timer: float = 0.0
var landing_squash_timer: float = 0.0
var landing_squash_strength: float = 0.0
var vault_pose_timer: float = 0.0
var dodge_timer: float = 0.0
var dodge_pose_timer: float = 0.0
var dodge_cooldown_timer: float = 0.0
var dodge_direction: Vector3 = Vector3.ZERO
var dodge_roll_sign: float = 1.0
var fire_cooldown: float = 0.0
var shots_fired: int = 0
var shots_hit: int = 0
const SHOT_RANGE: float = 38.0
const PICKUP_POLL_INTERVAL := 0.12
var last_shot_hit_count: int = 0
var last_shot_headshot_count: int = 0
var is_reloading: bool = false
var is_switching_weapon: bool = false
var current_weapon: String = "shotgun"
var pistol_ammo: int = 12
var pistol_reserve_ammo: int = 48
var pulse_rifle_ammo: int = 12
var pulse_rifle_reserve_ammo: int = 36
var has_pulse_rifle: bool = false
var has_acid_suit: bool = false
var pistol_visual: Node3D
var pulse_rifle_visual: Node3D
var knife_visual: Node3D
var knife_rest_position: Vector3 = Vector3(0.13, 1.035, -0.18)
var pistol_rest_position: Vector3 = Vector3(0.04, 1.05, -0.16)
var pulse_rifle_rest_position: Vector3 = Vector3(0.04, 1.05, -0.16)
var gun_visual: Node3D
var pump_handle: MeshInstance3D
var shot_sound_stream: AudioStreamWAV
var hit_sound_stream: AudioStreamWAV
var character_root: Node3D
var model_instance: Node3D
var model_skeleton: Skeleton3D
var model_animation_player: AnimationPlayer
var dodge_skeleton_modifier: SkeletonModifier3D
var active_model_animation: String = ""
var gun_rest_position: Vector3 = Vector3(0.22, 1.02, -0.22)
var body_mesh: MeshInstance3D
var arm_gear_nodes: Array[Node3D] = []
var skeletal_uniform_bindings: Array[Dictionary] = []
var weapon_ik_nodes: Array[SkeletonIK3D] = []
var weapon_ik_targets: Array[Node3D] = []
var head_pivot: Node3D
var left_arm_pivot: Node3D
var right_arm_pivot: Node3D
var left_leg_pivot: Node3D
var right_leg_pivot: Node3D
var walk_phase: float = 0.0
var is_sprinting: bool = false
var movement_acceleration: float = 14.0
var movement_deceleration: float = 18.0
var skeletal_uniform_update_accumulator: float = 0.0
var autopilot_wall_contact_timer: float = 0.0
var pickup_poll_accumulator: float = 0.0

func _ready() -> void:
	process_priority = 100
	add_to_group("player")
	# Keep the viewport's normal 1-pixel LOD threshold. This is a global
	# setting: setting it to 0 would also disable automatic LOD for every enemy
	# and environment mesh. The CI import disables LOD generation only for the
	# skinned survivor asset, whose face was damaged by automatic decimation.
	get_tree().root.mesh_lod_threshold = 1.0
	if is_instance_valid(game_manager) and game_manager.has_method("set_browser_startup_checkpoint"):
		game_manager.call("set_browser_startup_checkpoint", "player._ready:character_visuals:start")
	_add_character_visuals()
	if is_instance_valid(game_manager) and game_manager.has_method("set_browser_startup_checkpoint"):
		game_manager.call("set_browser_startup_checkpoint", "player._ready:character_visuals:complete")
	shot_sound_stream = _make_procedural_sound(false)
	hit_sound_stream = _make_procedural_sound(true)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = PLAYER_CAPSULE_RADIUS
	capsule.height = STANDING_CAPSULE_HEIGHT
	collision.shape = capsule
	collision.position.y = STANDING_CAPSULE_HEIGHT * 0.5
	player_collision_shape = collision
	standing_clearance_shape = CapsuleShape3D.new()
	standing_clearance_shape.radius = PLAYER_CAPSULE_RADIUS
	standing_clearance_shape.height = STANDING_CAPSULE_HEIGHT
	add_child(collision)
	collision_layer = 1
	collision_mask = 1

func _process(delta: float) -> void:
	# Detailed trouser/boot followers update many mesh transforms. On WebGL,
	# refresh at 15 Hz to reduce frame-time spikes while retaining smooth motion.
	var browser_profile := _is_browser_runtime()
	if browser_profile:
		skeletal_uniform_update_accumulator += delta
		if skeletal_uniform_update_accumulator < 0.066:
			return
		skeletal_uniform_update_accumulator = 0.0
	var started_usec := Time.get_ticks_usec() if browser_profile else 0
	_update_skeletal_uniform_layers()
	if browser_profile and is_instance_valid(game_manager) and game_manager.has_method("record_runtime_profile_sample"):
		game_manager.call("record_runtime_profile_sample", "player_skeletal_update", Time.get_ticks_usec() - started_usec)


func _unhandled_input(event: InputEvent) -> void:
	# GUI controls (AUTO DEMO, fire, pause, backpack, etc.) receive the click
	# first. Only an unhandled left click on the game viewport fires a weapon.
	# During AUTO DEMO, manual clicks must never generate target=manual shots.
	if is_instance_valid(game_manager) and bool(game_manager.get("autopilot_enabled")):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if is_instance_valid(game_manager) and game_manager.has_method("request_player_fire"):
			game_manager.call("request_player_fire", "mouse_left")
		else:
			request_fire()
		get_viewport().set_input_as_handled()


func request_jump() -> void:
	if is_instance_valid(game_manager) and bool(game_manager.get("autopilot_enabled")):
		return
	jump_buffer_timer = JUMP_BUFFER_SECONDS


func request_dodge(direction: Vector3 = Vector3.ZERO) -> void:
	if dodge_cooldown_timer > 0.0 or dodge_timer > 0.0 or not is_on_floor() or is_crouching or is_reloading or is_switching_weapon:
		return
	if is_instance_valid(game_manager):
		if bool(game_manager.get("autopilot_enabled")) or bool(game_manager.get("game_paused")) or bool(game_manager.get("game_finished")):
			return
	var dodge_world_direction := Vector3(direction.x, 0.0, direction.z)
	if dodge_world_direction.length_squared() < 0.04:
		var movement_input := Vector2(
			Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
			Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
		)
		if is_instance_valid(game_manager) and game_manager.has_method("get_keyboard_move_vector"):
			var keyboard_input: Vector2 = game_manager.call("get_keyboard_move_vector")
			if keyboard_input.length_squared() > 0.0:
				movement_input = keyboard_input
		if movement_input.length_squared() > 0.01:
			dodge_world_direction = Vector3(movement_input.x, 0.0, movement_input.y)
			if is_instance_valid(game_manager):
				dodge_world_direction = dodge_world_direction.rotated(Vector3.UP, -float(game_manager.get("camera_yaw")))
		else:
			dodge_world_direction = Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, rotation.y)
	if dodge_world_direction.length_squared() < 0.01:
		return
	dodge_direction = dodge_world_direction.normalized()
	dodge_roll_sign = -1.0 if dodge_direction.x < -0.1 else 1.0
	dodge_timer = DODGE_DURATION
	dodge_pose_timer = DODGE_DURATION
	dodge_cooldown_timer = DODGE_COOLDOWN
	jump_buffer_timer = 0.0
	_apply_posture_visual()


func get_dodge_cooldown_remaining() -> float:
	return maxf(0.0, dodge_cooldown_timer)


func get_dodge_cooldown_ratio() -> float:
	return clampf(get_dodge_cooldown_remaining() / DODGE_COOLDOWN, 0.0, 1.0)


func is_dodging() -> bool:
	return dodge_timer > 0.0


func _set_crouched(active: bool) -> void:
	if is_crouching == active:
		return
	is_crouching = active
	if is_instance_valid(player_collision_shape):
		var capsule := player_collision_shape.shape as CapsuleShape3D
		if is_instance_valid(capsule):
			capsule.height = CROUCH_CAPSULE_HEIGHT if active else STANDING_CAPSULE_HEIGHT
			player_collision_shape.position.y = capsule.height * 0.5
	_apply_posture_visual()


func _apply_posture_visual() -> void:
	if not is_instance_valid(character_root):
		return
	# Keep the feet planted. A small vertical compression on landing is layered
	# on top of the crouch scale so the two poses never overwrite each other.
	var vertical_scale := 0.72 if is_crouching else 1.0
	if landing_squash_timer > 0.0:
		var recovery := clampf(landing_squash_timer / LANDING_SQUASH_DURATION, 0.0, 1.0)
		vertical_scale *= 1.0 - landing_squash_strength * sin(recovery * PI * 0.5)
	character_root.scale = Vector3(1.0, vertical_scale, 1.0)
	var vault_blend := clampf(vault_pose_timer / VAULT_POSE_DURATION, 0.0, 1.0)
	var dodge_blend := clampf(dodge_pose_timer / DODGE_DURATION, 0.0, 1.0)
	character_root.scale.y *= 1.0 - 0.10 * dodge_blend
	character_root.rotation.x = -0.10 * vault_blend - 0.08 * dodge_blend
	character_root.rotation.z = dodge_roll_sign * DODGE_POSE_LEAN * sin(dodge_blend * PI)
	if is_instance_valid(dodge_skeleton_modifier):
		dodge_skeleton_modifier.call("set_dodge_state", 1.0 - dodge_blend, dodge_roll_sign)


func _register_landing_feedback(vertical_speed: float) -> void:
	landing_squash_strength = clampf(vertical_speed / 7.0, 0.0, 1.0) * LANDING_SQUASH_MAX_STRENGTH
	landing_squash_timer = LANDING_SQUASH_DURATION
	_apply_posture_visual()


func _try_low_obstacle_vault(direction: Vector3) -> bool:
	var horizontal_direction := Vector3(direction.x, 0.0, direction.z)
	if horizontal_direction.length_squared() < 0.16 or not is_on_floor() or is_crouching:
		return false
	var forward := horizontal_direction.normalized()

	# First prove that a low obstruction is actually in the survivor's path.
	var front_collision := KinematicCollision3D.new()
	if not test_move(global_transform, forward * LOW_VAULT_PROBE_DISTANCE, front_collision):
		return false
	if front_collision.get_normal().y > 0.35:
		return false

	# Test the complete capsule through each leg before moving the live body.
	var raised_transform := global_transform
	raised_transform.origin += Vector3.UP * LOW_VAULT_LIFT
	var upward_collision := KinematicCollision3D.new()
	if test_move(global_transform, Vector3.UP * LOW_VAULT_LIFT, upward_collision):
		return false

	var forward_transform := raised_transform
	forward_transform.origin += forward * LOW_VAULT_FORWARD_DISTANCE
	var forward_collision := KinematicCollision3D.new()
	if test_move(raised_transform, forward * LOW_VAULT_FORWARD_DISTANCE, forward_collision):
		return false

	var landing_collision := KinematicCollision3D.new()
	var down_distance := LOW_VAULT_LIFT + 0.30
	if not test_move(forward_transform, Vector3.DOWN * down_distance, landing_collision):
		return false
	if landing_collision.get_normal().y < 0.70:
		return false
	var landing_travel := landing_collision.get_travel()
	if landing_travel.length_squared() < 0.01:
		return false

	global_position = forward_transform.origin + landing_travel + Vector3.UP * 0.02
	velocity.y = 0.0
	vault_pose_timer = VAULT_POSE_DURATION
	_apply_posture_visual()
	return true


func _update_landing_feedback(delta: float) -> void:
	var posture_changed := false
	if landing_squash_timer > 0.0:
		landing_squash_timer = maxf(0.0, landing_squash_timer - delta)
		if landing_squash_timer <= 0.0:
			landing_squash_strength = 0.0
		posture_changed = true
	if vault_pose_timer > 0.0:
		vault_pose_timer = maxf(0.0, vault_pose_timer - delta)
		posture_changed = true
	if dodge_pose_timer > 0.0:
		dodge_pose_timer = maxf(0.0, dodge_pose_timer - delta)
		posture_changed = true
	if posture_changed:
		_apply_posture_visual()


func _can_stand_up() -> bool:
	if not is_instance_valid(standing_clearance_shape) or not is_inside_tree():
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = standing_clearance_shape
	# Lift the test capsule slightly so contact with the floor itself is not
	# mistaken for a ceiling obstruction.
	query.transform = global_transform * Transform3D(Basis(), Vector3(0.0, STANDING_CAPSULE_HEIGHT * 0.5 + 0.04, 0.0))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_shape(query, 8).is_empty()


func _physics_process(delta: float) -> void:
	var was_on_floor := is_on_floor()
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	dodge_timer = maxf(0.0, dodge_timer - delta)
	dodge_cooldown_timer = maxf(0.0, dodge_cooldown_timer - delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	var crouch_requested := Input.is_action_pressed("crouch") and is_on_floor()
	if crouch_requested:
		_set_crouched(true)
	elif is_crouching and _can_stand_up():
		_set_crouched(false)

	var jump_requested := jump_buffer_timer > 0.0 and is_on_floor()
	if jump_requested and is_crouching and _can_stand_up():
		_set_crouched(false)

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
	var input_strength := minf(input_vector.length(), 1.0)
	if input_vector.length() > 1.0:
		input_vector = input_vector.normalized()

	var direction := Vector3(input_vector.x, 0.0, input_vector.y)
	if game_manager and game_manager.has_method("get"):
		# camera_yaw is positive when the view turns right. Godot's positive
		# Y rotation turns a forward (-Z) vector left, so invert the yaw here
		# to keep movement aligned with the camera's camera_forward basis.
		direction = direction.rotated(Vector3.UP, -float(game_manager.get("camera_yaw")))
	if direction.length_squared() > 0.0001:
		direction = direction.normalized()

	if Input.is_action_just_pressed("dodge"):
		request_dodge(direction)

	if jump_requested and not is_crouching:
		if not _try_low_obstacle_vault(direction):
			velocity.y = JUMP_VELOCITY
		jump_buffer_timer = 0.0

	var sprint_requested := false
	if is_instance_valid(game_manager) and game_manager.has_method("is_sprint_pressed"):
		sprint_requested = bool(game_manager.call("is_sprint_pressed"))
	is_sprinting = sprint_requested and not is_crouching and input_strength > 0.08
	var movement_multiplier := CROUCH_SPEED_MULTIPLIER if is_crouching else (1.5 if is_sprinting else 1.0)
	var target_speed := move_speed * movement_multiplier * input_strength
	var current_horizontal := Vector2(velocity.x, velocity.z)
	var current_speed := current_horizontal.length()

	if dodge_timer > 0.0:
		current_horizontal = Vector2(dodge_direction.x, dodge_direction.z) * DODGE_SPEED
	elif input_strength > 0.08 and direction.length_squared() > 0.01:
		# The imported survivor mesh is corrected with a local 180-degree
		# rotation (see _build_character_model). Godot's positive Y rotation
		# turns its -Z forward axis toward -X, so left (-X) input must increase
		# body yaw and right (+X) input must decrease it.
		var target_yaw := atan2(-direction.x, -direction.z)
		# Steer body and velocity using the same visual-forward convention.
		var current_yaw := rotation.y
		if current_speed > 0.12:
			current_yaw = atan2(-current_horizontal.x, -current_horizontal.y)
		var autopilot_turning_mode := is_instance_valid(game_manager) and bool(game_manager.get("autopilot_enabled"))
		var turn_rate := 6.5 if is_sprinting else 9.0
		if autopilot_turning_mode:
			# Keep body turns readable at the same time the camera is eased.
			turn_rate = 3.2 if is_sprinting else 4.0
		if current_speed <= 0.12:
			turn_rate = 6.0 if autopilot_turning_mode else 11.0
		var steered_yaw := rotate_toward(current_yaw, target_yaw, turn_rate * delta)
		rotation.y = steered_yaw
		var steered_direction := Vector2(-sin(steered_yaw), -cos(steered_yaw))
		var next_speed := move_toward(current_speed, target_speed, movement_acceleration * delta)
		current_horizontal = steered_direction * next_speed
	else:
		current_horizontal = current_horizontal.move_toward(Vector2.ZERO, movement_deceleration * delta)

	velocity.x = current_horizontal.x
	velocity.z = current_horizontal.y
	var landing_velocity := velocity.y
	move_and_slide()
	if not was_on_floor and is_on_floor():
		_register_landing_feedback(absf(landing_velocity))
	_update_landing_feedback(delta)

	# AUTO DEMO must not retain a movement vector when physics has pinned the
	# survivor against a wall. Require sustained wall contact and near-zero
	# post-collision speed so ordinary wall sliding is not mistaken for a stall.
	var autopilot_active := is_instance_valid(game_manager) and bool(game_manager.get("autopilot_enabled"))
	var pinned_against_wall := autopilot_active and input_strength > 0.15 and is_on_wall() and Vector2(velocity.x, velocity.z).length() < 0.18
	if pinned_against_wall:
		autopilot_wall_contact_timer += delta
		if autopilot_wall_contact_timer >= 0.55:
			autopilot_wall_contact_timer = 0.0
			if game_manager.has_method("notify_autopilot_wall_stall"):
				game_manager.call("notify_autopilot_wall_stall", global_position, direction)
	else:
		autopilot_wall_contact_timer = 0.0

	_animate_character(delta)
	pickup_poll_accumulator += delta
	if pickup_poll_accumulator >= PICKUP_POLL_INTERVAL:
		pickup_poll_accumulator = fmod(pickup_poll_accumulator, PICKUP_POLL_INTERVAL)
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

	# Use a real textured, skinned human mesh instead of constructing a body
	# from primitive boxes and capsules.
	var model_scene := load("res://assets/player_base.glb") as PackedScene
	if model_scene == null:
		push_error("PLAYER MODEL MISSING: res://assets/player_base.glb")
		return

	model_instance = model_scene.instantiate() as Node3D
	model_instance.name = "HumanSurvivor"
	# The source mesh faces +Z; the game character's forward axis is -Z.
	model_instance.rotation.y = PI
	character_root.add_child(model_instance)

	model_skeleton = model_instance.find_child("Skeleton3D", true, false) as Skeleton3D
	model_animation_player = model_instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	# The imported GLB marks both locomotion clips as one-shots. A character
	# must keep cycling its gait for as long as movement input is held.
	if is_instance_valid(model_animation_player):
		for animation_name in ["walk", "run"]:
			if model_animation_player.has_animation(animation_name):
				var locomotion_clip := model_animation_player.get_animation(animation_name)
				locomotion_clip.loop_mode = Animation.LOOP_LINEAR

	# Keep the imported face and body texture untouched. The source asset uses one
	# skinned mesh for both skin and clothing; runtime shader recoloring can create
	# mask-like artifacts around the mouth. Retain the mesh reference for diagnostics.
	body_mesh = model_instance.find_child("char1", true, false) as MeshInstance3D
	if is_instance_valid(body_mesh):
		# Keep this high-poly skinned mesh on its original geometry. LOD decimation
		# has already reported malformed face normals for this imported asset.
		body_mesh.lod_bias = 1000000.0
	_apply_leg_fabric_material()
	_build_skeletal_uniform_layers()

	# Clean, close-fitting police uniform. Do not add a raised chest carrier,
	# shoulder pads, straps or chest pouches: the base shirt supplies the silhouette.
	var strap_material := _character_material(Color(0.018, 0.024, 0.038), 0.96)
	var pouch_material := _character_material(Color(0.045, 0.055, 0.075), 0.94)
	var metal_material := _character_material(Color(0.62, 0.67, 0.72), 0.34, 0.72)
	var badge_material := _character_material(Color(0.72, 0.56, 0.20), 0.30, 0.78)


	var belt := MeshInstance3D.new()
	var belt_mesh := TorusMesh.new()
	belt_mesh.inner_radius = 0.185
	belt_mesh.outer_radius = 0.225
	belt.mesh = belt_mesh
	belt.position = Vector3(0.0, 0.91, 0.0)
	belt.material_override = strap_material
	character_root.add_child(belt)
	var belt_buckle := _add_character_box(character_root, Vector3(0.075, 0.075, 0.025), Vector3(0.0, 0.91, -0.215), metal_material)
	belt_buckle.name = "PoliceDutyBeltBuckle"
	var sidearm_holster := _add_character_box(character_root, Vector3(0.105, 0.205, 0.105), Vector3(0.245, 0.84, -0.045), strap_material)
	sidearm_holster.name = "PoliceSidearmHolster"
	var handcuff_case := _add_character_box(character_root, Vector3(0.115, 0.105, 0.09), Vector3(-0.245, 0.89, -0.035), pouch_material)
	handcuff_case.name = "PoliceHandcuffCase"
	var flashlight_case := _add_character_box(character_root, Vector3(0.065, 0.16, 0.07), Vector3(0.16, 0.88, 0.04), pouch_material)
	flashlight_case.name = "PoliceFlashlightCase"

	# The survivor carries no backpack. Keep the silhouette close to the body;
	# radio and utility equipment stay on the waist belt instead of the shoulders.
	var belt_radio := _add_character_box(character_root, Vector3(0.075, 0.12, 0.055), Vector3(-0.245, 0.91, 0.11), pouch_material)
	belt_radio.name = "PoliceBeltRadio"
	_add_character_box(character_root, Vector3(0.012, 0.065, 0.012), Vector3(-0.245, 1.00, 0.11), metal_material)
	var police_marking := Label3D.new()
	police_marking.name = "PoliceVestMarking"
	police_marking.text = "POLICE"
	police_marking.font_size = 34
	police_marking.pixel_size = 0.0022
	police_marking.outline_size = 8
	police_marking.modulate = Color(0.86, 0.91, 1.0)
	police_marking.position = Vector3(0.0, 1.255, -0.17)
	character_root.add_child(police_marking)
	var chest_badge := _add_character_sphere(character_root, Vector3(-0.155, 1.30, -0.17), Vector3(0.030, 0.042, 0.008), badge_material)
	chest_badge.name = "PoliceChestBadge"
	var badge_glint := _add_character_sphere(character_root, Vector3(-0.155, 1.302, -0.179), Vector3(0.008, 0.012, 0.003), metal_material)
	badge_glint.name = "PoliceChestBadgeGlint"

	# Keep weapon handling and the waist equipment; the shoulder/chest silhouette
	# remains free of bulky armor, packs, straps and protruding rank tabs.
	_build_attached_shotgun()
	_build_attached_pistol()
	_build_attached_knife()
	_build_attached_pulse_rifle()
	_setup_dodge_skeleton_modifier()


func _setup_dodge_skeleton_modifier() -> void:
	if not is_instance_valid(model_skeleton):
		return
	var modifier_script := load("res://scripts/dodge_skeleton_modifier.gd") as Script
	if modifier_script == null:
		push_error("TACTICAL_DODGE_POSE_ERROR: skeleton modifier script is missing")
		return
	var modifier_instance := modifier_script.new() as SkeletonModifier3D
	if not is_instance_valid(modifier_instance):
		push_error("TACTICAL_DODGE_POSE_ERROR: could not create skeleton modifier")
		return
	modifier_instance.name = "TacticalDodgePoseModifier"
	model_skeleton.add_child(modifier_instance)
	dodge_skeleton_modifier = modifier_instance
	dodge_skeleton_modifier.call("set_dodge_state", 0.0, dodge_roll_sign)



func _apply_leg_fabric_material() -> void:
	if not is_instance_valid(body_mesh) or body_mesh.mesh == null or body_mesh.mesh.get_surface_count() == 0:
		push_error("POLICE LEG FABRIC ERROR: survivor mesh is not available")
		return
	if not is_instance_valid(model_skeleton):
		push_error("POLICE LEG FABRIC ERROR: skeleton is not available")
		return

	var source_material := body_mesh.mesh.surface_get_material(0) as StandardMaterial3D
	if source_material == null or source_material.albedo_texture == null:
		push_error("POLICE LEG FABRIC ERROR: original textured skin material is unavailable")
		return

	var mesh_skin: Skin = body_mesh.skin
	if mesh_skin == null:
		var skin_reference := body_mesh.get_skin_reference()
		if skin_reference != null:
			mesh_skin = skin_reference.get_skin()
	if mesh_skin == null or mesh_skin.get_bind_count() == 0:
		push_error("POLICE LEG FABRIC ERROR: imported survivor has no usable Skin bind list")
		return

	# Resolve the imported Skin palette by bone name. The shader receives bind-list
	# indices, not Skeleton3D bone indices, so this remains correct if the GLB palette
	# order changes.
	var left_upper := _resolve_skin_bind_index(mesh_skin, "LeftUpLeg")
	var left_lower := _resolve_skin_bind_index(mesh_skin, "LeftLeg")
	var right_upper := _resolve_skin_bind_index(mesh_skin, "RightUpLeg")
	var right_lower := _resolve_skin_bind_index(mesh_skin, "RightLeg")
	var left_foot := _resolve_skin_bind_index(mesh_skin, "LeftFoot")
	var left_toe := _resolve_skin_bind_index(mesh_skin, "LeftToeBase")
	var right_foot := _resolve_skin_bind_index(mesh_skin, "RightFoot")
	var right_toe := _resolve_skin_bind_index(mesh_skin, "RightToeBase")
	if min(left_upper, left_lower, right_upper, right_lower, left_foot, left_toe, right_foot, right_toe) < 0:
		push_error("POLICE LEG FABRIC ERROR: one or more leg/foot skin binds are missing")
		return

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D base_texture : source_color, filter_linear_mipmap;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap;
uniform bool has_normal_map = false;
uniform vec4 base_tint : source_color = vec4(1.0);
uniform float source_roughness = 0.88;
uniform float source_metallic = 0.0;

uniform int left_upper_leg_bind = -1;
uniform int left_lower_leg_bind = -1;
uniform int right_upper_leg_bind = -1;
uniform int right_lower_leg_bind = -1;
uniform int left_foot_bind = -1;
uniform int left_toe_bind = -1;
uniform int right_foot_bind = -1;
uniform int right_toe_bind = -1;

varying float trouser_skin_weight;
varying float boot_skin_weight;

float influence_for_bind(uvec4 indices, vec4 weights, int bind_index) {
	if (bind_index < 0) {
		return 0.0;
	}
	float total = 0.0;
	if (int(indices.x) == bind_index) total += weights.x;
	if (int(indices.y) == bind_index) total += weights.y;
	if (int(indices.z) == bind_index) total += weights.z;
	if (int(indices.w) == bind_index) total += weights.w;
	return total;
}

void vertex() {
	trouser_skin_weight =
		influence_for_bind(BONE_INDICES, BONE_WEIGHTS, left_upper_leg_bind) +
		influence_for_bind(BONE_INDICES, BONE_WEIGHTS, left_lower_leg_bind) +
		influence_for_bind(BONE_INDICES, BONE_WEIGHTS, right_upper_leg_bind) +
		influence_for_bind(BONE_INDICES, BONE_WEIGHTS, right_lower_leg_bind);
	boot_skin_weight =
		influence_for_bind(BONE_INDICES, BONE_WEIGHTS, left_foot_bind) +
		influence_for_bind(BONE_INDICES, BONE_WEIGHTS, left_toe_bind) +
		influence_for_bind(BONE_INDICES, BONE_WEIGHTS, right_foot_bind) +
		influence_for_bind(BONE_INDICES, BONE_WEIGHTS, right_toe_bind);
}

void fragment() {
	vec4 texel = texture(base_texture, UV) * base_tint;
	float luminance = dot(texel.rgb, vec3(0.299, 0.587, 0.114));

	// Paint the original skinned leg surface itself. Both thigh and shin weights
	// are combined, so the knee remains covered while the leg bends and twists.
	// The torso, neck and head bones are intentionally not included.
	float trouser_mask = smoothstep(0.0, 0.055, trouser_skin_weight);
	float boot_mask = smoothstep(0.015, 0.16, boot_skin_weight);
	vec3 trouser_color = vec3(0.022, 0.038, 0.080) * (0.82 + luminance * 0.24);
	vec3 boot_color = vec3(0.009, 0.012, 0.018) * (0.74 + luminance * 0.20);
	vec3 final_color = mix(texel.rgb, trouser_color, trouser_mask);
	final_color = mix(final_color, boot_color, boot_mask);
	ALBEDO = final_color;

	if (has_normal_map) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
	}
	ROUGHNESS = source_roughness;
	METALLIC = source_metallic;
}
"""

	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("base_texture", source_material.albedo_texture)
	material.set_shader_parameter("base_tint", source_material.albedo_color)
	material.set_shader_parameter("has_normal_map", source_material.normal_enabled and source_material.normal_texture != null)
	material.set_shader_parameter("source_roughness", source_material.roughness)
	material.set_shader_parameter("source_metallic", source_material.metallic)
	material.set_shader_parameter("left_upper_leg_bind", left_upper)
	material.set_shader_parameter("left_lower_leg_bind", left_lower)
	material.set_shader_parameter("right_upper_leg_bind", right_upper)
	material.set_shader_parameter("right_lower_leg_bind", right_lower)
	material.set_shader_parameter("left_foot_bind", left_foot)
	material.set_shader_parameter("left_toe_bind", left_toe)
	material.set_shader_parameter("right_foot_bind", right_foot)
	material.set_shader_parameter("right_toe_bind", right_toe)
	if source_material.normal_enabled and source_material.normal_texture != null:
		material.set_shader_parameter("normal_texture", source_material.normal_texture)

	body_mesh.set_surface_override_material(0, material)
	print("POLICE_LEG_FABRIC_BIND_PALETTE: trouser=%d,%d,%d,%d boot=%d,%d,%d,%d bind_count=%d" % [
		left_upper, left_lower, right_upper, right_lower,
		left_foot, left_toe, right_foot, right_toe, mesh_skin.get_bind_count()
	])


func _resolve_skin_bind_index(mesh_skin: Skin, skeleton_bone_name: String) -> int:
	if mesh_skin == null:
		return -1
	var skeleton_bone_index: int = model_skeleton.find_bone(skeleton_bone_name)
	if skeleton_bone_index < 0:
		return -1
	for bind_index in range(mesh_skin.get_bind_count()):
		var bind_name: StringName = mesh_skin.get_bind_name(bind_index)
		if not bind_name.is_empty():
			if String(bind_name) == skeleton_bone_name:
				return bind_index
		elif mesh_skin.get_bind_bone(bind_index) == skeleton_bone_index:
			return bind_index
	return -1


func _build_skeletal_uniform_layers() -> void:
	if not is_instance_valid(model_skeleton):
		return
	var uniform_material := _character_material(Color(0.055, 0.105, 0.205), 0.90)
	var sleeve_trim := _character_material(Color(0.075, 0.145, 0.265), 0.86)
	var guard_material := _character_material(Color(0.020, 0.030, 0.052), 0.72)
	var glove_material := _character_material(Color(0.018, 0.022, 0.032), 0.88)
	var metal_material := _character_material(Color(0.58, 0.68, 0.82), 0.34, 0.64)
	var trouser_material := _character_material(Color(0.022, 0.038, 0.082), 0.96)
	var trouser_trim := _character_material(Color(0.055, 0.090, 0.16), 0.92)
	var boot_material := _character_material(Color(0.018, 0.022, 0.028), 0.78)
	var boot_sole_material := _character_material(Color(0.008, 0.010, 0.014), 0.98)

	# Tailored navy sleeves, black duty gloves and discreet protective guards.
	for side in ["Left", "Right"]:
		var upper_bone: String = side + "Arm"
		if model_skeleton.find_bone(upper_bone) >= 0:
			var upper := _create_bone_attachment(upper_bone)
			var upper_sleeve := _add_character_capsule(upper, 7.7, 31.0, Vector3(0.0, 8.0, 0.0), uniform_material)
			upper_sleeve.name = side + "PoliceUniformSleeve"
			arm_gear_nodes.append(upper)

		var forearm_bone: String = side + "ForeArm"
		if model_skeleton.find_bone(forearm_bone) >= 0:
			var forearm := _create_bone_attachment(forearm_bone)
			var forearm_sleeve := _add_character_capsule(forearm, 6.2, 28.0, Vector3(0.0, 13.0, 0.0), sleeve_trim)
			forearm_sleeve.name = side + "PoliceForearmSleeve"
			var forearm_guard := _add_character_box(forearm, Vector3(7.2, 10.0, 1.2), Vector3(0.0, 12.0, 5.2), guard_material)
			forearm_guard.name = side + "ForearmGuard"
			arm_gear_nodes.append(forearm)

		var hand_bone: String = side + "Hand"
		if model_skeleton.find_bone(hand_bone) >= 0:
			var hand := _create_bone_attachment(hand_bone)
			var glove := MeshInstance3D.new()
			var glove_mesh := SphereMesh.new()
			glove_mesh.radius = 7.8
			glove_mesh.height = 15.6
			glove.mesh = glove_mesh
			glove.scale = Vector3(1.0, 0.75, 1.15)
			glove.material_override = glove_material
			glove.name = side + "PoliceDutyGlove"
			hand.add_child(glove)
			arm_gear_nodes.append(hand)

	# No epaulettes or rank bars are attached to the shoulders.

	# Build police trousers and combat boots as explicit bone-pose followers.
	# Their roots live under character_root and are synchronized every frame from
	# Skeleton3D global poses. This avoids stale BoneAttachment offsets and makes
	# every garment transform measurable against the animated skeleton.
	for side in ["Left", "Right"]:
		var upper_leg_bone: String = side + "UpLeg"
		var lower_leg_bone: String = side + "Leg"
		var foot_bone: String = side + "Foot"
		var toe_bone: String = side + "ToeBase"
		var upper_index: int = model_skeleton.find_bone(upper_leg_bone)
		var lower_index: int = model_skeleton.find_bone(lower_leg_bone)
		var foot_index: int = model_skeleton.find_bone(foot_bone)
		var toe_index: int = model_skeleton.find_bone(toe_bone)
		if upper_index < 0 or lower_index < 0 or foot_index < 0 or toe_index < 0:
			push_error("POLICE GEAR RIG ERROR: missing complete leg/foot chain for " + side)
			continue

		var upper_root := Node3D.new()
		upper_root.name = side + "PoliceUpperTrouserRoot"
		character_root.add_child(upper_root)
		var upper_trouser := _add_character_capsule(upper_root, 11.8, 100.0, Vector3.ZERO, trouser_material)
		upper_trouser.name = side + "FullLengthTrouserUpper"
		var upper_seam := _add_character_box(upper_root, Vector3(1.2, 100.0, 1.0), Vector3.ZERO, trouser_trim)
		upper_seam.name = side + "PoliceTrouserOuterSeam"
		var cargo_pocket := _add_character_box(upper_root, Vector3(9.0, 10.0, 2.2), Vector3.ZERO, trouser_trim)
		cargo_pocket.name = side + "PoliceTrouserCargoPocket"

		var lower_root := Node3D.new()
		lower_root.name = side + "PoliceLowerTrouserRoot"
		character_root.add_child(lower_root)
		var lower_trouser := _add_character_capsule(lower_root, 10.2, 100.0, Vector3.ZERO, trouser_material)
		lower_trouser.name = side + "FullLengthTrouserLower"
		var lower_seam := _add_character_box(lower_root, Vector3(1.2, 100.0, 1.0), Vector3.ZERO, trouser_trim)
		lower_seam.name = side + "PoliceTrouserLowerSeam"
		var knee_rear_cover := _add_character_capsule(lower_root, 12.0, 25.0, Vector3.ZERO, trouser_material)
		knee_rear_cover.name = side + "PoliceKneeRearCoverage"
		var knee_pad := _add_character_box(lower_root, Vector3(12.0, 10.5, 1.8), Vector3.ZERO, guard_material)
		knee_pad.name = side + "PoliceKneeGuard"

		var foot_root := Node3D.new()
		foot_root.name = side + "PoliceCombatBootRoot"
		character_root.add_child(foot_root)
		var boot_upper := _add_character_box(foot_root, Vector3(16.0, 10.0, 28.0), Vector3.ZERO, boot_material)
		boot_upper.name = side + "PoliceCombatBootUpper"
		var boot_ankle := _add_character_box(foot_root, Vector3(15.0, 18.0, 13.0), Vector3.ZERO, boot_material)
		boot_ankle.name = side + "PoliceCombatBootAnkle"
		var boot_toe := _add_character_sphere(foot_root, Vector3.ZERO, Vector3(9.0, 6.0, 8.5), boot_material)
		boot_toe.name = side + "PoliceCombatBootToe"
		var boot_sole := _add_character_box(foot_root, Vector3(17.5, 3.6, 30.0), Vector3.ZERO, boot_sole_material)
		boot_sole.name = side + "PoliceCombatBootSole"
		var boot_laces: Array[MeshInstance3D] = []
		var lace_material := _character_material(Color(0.22, 0.24, 0.28), 0.78)
		for lace_index in range(4):
			var lace := _add_character_box(foot_root, Vector3(9.0, 0.75, 1.1), Vector3.ZERO, lace_material)
			lace.name = side + "PoliceBootLace" + str(lace_index + 1)
			boot_laces.append(lace)

		skeletal_uniform_bindings.append({
			"side": side,
			"upper_bone": upper_leg_bone,
			"lower_bone": lower_leg_bone,
			"foot_bone": foot_bone,
			"toe_bone": toe_bone,
			"upper_index": upper_index,
			"lower_index": lower_index,
			"foot_index": foot_index,
			"toe_index": toe_index,
			"upper_root": upper_root,
			"upper_trouser": upper_trouser,
			"upper_seam": upper_seam,
			"cargo_pocket": cargo_pocket,
			"lower_root": lower_root,
			"lower_trouser": lower_trouser,
			"lower_seam": lower_seam,
			"knee_rear_cover": knee_rear_cover,
			"knee_pad": knee_pad,
			"foot_root": foot_root,
			"boot_upper": boot_upper,
			"boot_ankle": boot_ankle,
			"boot_toe": boot_toe,
			"boot_sole": boot_sole,
			"boot_laces": boot_laces
		})

	_update_skeletal_uniform_layers()


func _update_skeletal_uniform_layers() -> void:
	if not is_instance_valid(character_root) or not is_instance_valid(model_skeleton):
		return
	if skeletal_uniform_bindings.is_empty():
		return

	# Convert skeleton-space bone poses into character_root local transforms.
	# This includes the GLB import scale/rotation and the live character turn.
	var skeleton_to_character: Transform3D = character_root.global_transform.affine_inverse() * model_skeleton.global_transform
	for binding in skeletal_uniform_bindings:
		var upper_index: int = int(binding["upper_index"])
		var lower_index: int = int(binding["lower_index"])
		var foot_index: int = int(binding["foot_index"])
		var toe_index: int = int(binding["toe_index"])
		if upper_index < 0 or lower_index < 0 or foot_index < 0 or toe_index < 0:
			continue

		var upper_pose: Transform3D = model_skeleton.get_bone_global_pose(upper_index)
		var knee_pose: Transform3D = model_skeleton.get_bone_global_pose(lower_index)
		var foot_pose: Transform3D = model_skeleton.get_bone_global_pose(foot_index)
		var toe_pose: Transform3D = model_skeleton.get_bone_global_pose(toe_index)

		var upper_root := binding["upper_root"] as Node3D
		var lower_root := binding["lower_root"] as Node3D
		var foot_root := binding["foot_root"] as Node3D
		upper_root.transform = skeleton_to_character * upper_pose
		lower_root.transform = skeleton_to_character * knee_pose
		foot_root.transform = skeleton_to_character * foot_pose

		# Recalculate segment vectors from the animated pose. The knee can bend
		# independently, so a rest-pose capsule alone is not enough.
		var upper_delta: Vector3 = upper_pose.basis.orthonormalized().inverse() * (knee_pose.origin - upper_pose.origin)
		var upper_length: float = upper_delta.length()
		if upper_length > 0.1:
			var upper_direction := upper_delta / upper_length
			var upper_rotation := Quaternion(Vector3.UP, upper_direction)
			var upper_trouser := binding["upper_trouser"] as MeshInstance3D
			var upper_capsule := upper_trouser.mesh as CapsuleMesh
			upper_capsule.height = upper_length + 24.0
			upper_trouser.quaternion = upper_rotation
			upper_trouser.position = upper_direction * (upper_length * 0.5)
			var upper_seam := binding["upper_seam"] as MeshInstance3D
			var upper_seam_mesh := upper_seam.mesh as BoxMesh
			upper_seam_mesh.size.y = upper_length + 18.0
			upper_seam.quaternion = upper_rotation
			upper_seam.position = upper_direction * (upper_length * 0.5) + upper_rotation * Vector3(8.0, 0.0, 0.0)
			var cargo_pocket := binding["cargo_pocket"] as MeshInstance3D
			cargo_pocket.quaternion = upper_rotation
			cargo_pocket.position = upper_direction * (upper_length * 0.43) + upper_rotation * Vector3(7.0, 0.0, 4.0)

		var lower_delta: Vector3 = knee_pose.basis.orthonormalized().inverse() * (foot_pose.origin - knee_pose.origin)
		var lower_length: float = lower_delta.length()
		if lower_length > 0.1:
			var lower_direction := lower_delta / lower_length
			var lower_rotation := Quaternion(Vector3.UP, lower_direction)
			var lower_trouser := binding["lower_trouser"] as MeshInstance3D
			var lower_capsule := lower_trouser.mesh as CapsuleMesh
			lower_capsule.height = lower_length + 30.0
			lower_trouser.quaternion = lower_rotation
			lower_trouser.position = lower_direction * (lower_length * 0.5)
			var lower_seam := binding["lower_seam"] as MeshInstance3D
			var lower_seam_mesh := lower_seam.mesh as BoxMesh
			lower_seam_mesh.size.y = lower_length + 24.0
			lower_seam.quaternion = lower_rotation
			lower_seam.position = lower_direction * (lower_length * 0.5) + lower_rotation * Vector3(7.5, 0.0, 0.0)
			var knee_cover := binding["knee_rear_cover"] as MeshInstance3D
			var knee_capsule := knee_cover.mesh as CapsuleMesh
			knee_capsule.height = 25.0
			knee_cover.quaternion = lower_rotation
			knee_cover.position = lower_direction * 4.0
			var knee_pad := binding["knee_pad"] as MeshInstance3D
			knee_pad.quaternion = lower_rotation
			knee_pad.position = lower_direction * 4.0 + lower_rotation * Vector3(0.0, 0.0, -7.0)

		# A real boot silhouette is built around the live ankle-to-toe direction.
		var foot_basis: Basis = foot_pose.basis.orthonormalized()
		var foot_forward: Vector3 = (foot_basis.inverse() * (toe_pose.origin - foot_pose.origin)).normalized()
		if foot_forward.length_squared() < 0.9:
			continue
		var foot_up: Vector3 = foot_basis.inverse() * Vector3.UP
		foot_up = (foot_up - foot_forward * foot_up.dot(foot_forward)).normalized()
		var foot_right: Vector3 = foot_up.cross(foot_forward).normalized()
		foot_up = foot_forward.cross(foot_right).normalized()
		var shoe_basis := Basis(foot_right, foot_up, foot_forward)
		var foot_length: float = foot_pose.origin.distance_to(toe_pose.origin)
		var shoe_length: float = maxf(foot_length + 8.0, 24.0)
		var shoe_center: Vector3 = foot_forward * (foot_length * 0.50) + foot_up * -4.2

		var boot_upper := binding["boot_upper"] as MeshInstance3D
		var upper_box := boot_upper.mesh as BoxMesh
		upper_box.size = Vector3(16.0, 10.0, shoe_length)
		boot_upper.basis = shoe_basis
		boot_upper.position = shoe_center

		var boot_ankle := binding["boot_ankle"] as MeshInstance3D
		boot_ankle.basis = shoe_basis
		boot_ankle.position = foot_up * 5.0 + foot_forward * -2.5

		var boot_toe := binding["boot_toe"] as MeshInstance3D
		boot_toe.basis = shoe_basis
		boot_toe.position = foot_forward * (foot_length + 2.5) + foot_up * -4.0

		var boot_sole := binding["boot_sole"] as MeshInstance3D
		var sole_box := boot_sole.mesh as BoxMesh
		sole_box.size = Vector3(17.5, 3.6, shoe_length + 2.0)
		boot_sole.basis = shoe_basis
		boot_sole.position = shoe_center + foot_up * -5.4

		var boot_laces: Array = binding["boot_laces"]
		for lace_index in range(boot_laces.size()):
			var lace := boot_laces[lace_index] as MeshInstance3D
			lace.basis = shoe_basis
			lace.position = foot_forward * (foot_length * (0.24 + float(lace_index) * 0.12)) + foot_up * 0.05


func _add_bone_aligned_trouser(attachment: BoneAttachment3D, start_bone_name: String, end_bone_name: String, radius: float, material: Material, object_name: String) -> MeshInstance3D:
	var start_index: int = model_skeleton.find_bone(start_bone_name)
	var end_index: int = model_skeleton.find_bone(end_bone_name)
	if start_index < 0 or end_index < 0:
		push_error("POLICE TROUSER ERROR: cannot find segment " + start_bone_name + " -> " + end_bone_name)
		return null

	var start_pose: Transform3D = model_skeleton.get_bone_global_pose(start_index)
	var end_pose: Transform3D = model_skeleton.get_bone_global_pose(end_index)
	var segment_in_skeleton_space: Vector3 = end_pose.origin - start_pose.origin
	var segment_in_bone_space: Vector3 = start_pose.basis.orthonormalized().inverse() * segment_in_skeleton_space
	var segment_length: float = segment_in_bone_space.length()
	if segment_length < 1.0:
		push_error("POLICE TROUSER ERROR: bone segment is too short: " + start_bone_name + " -> " + end_bone_name)
		return null

	var segment_direction: Vector3 = segment_in_bone_space / segment_length
	# Add extra coverage at both ends so the knee and boot top cannot reveal
	# the source skin mesh during a running stride or deep animation pose.
	var end_overlap: float = maxf(10.0, radius * 0.9)
	var trouser := _add_character_capsule(attachment, radius, segment_length + end_overlap * 2.0, segment_direction * (segment_length * 0.5), material)
	trouser.name = object_name
	trouser.quaternion = Quaternion(Vector3.UP, segment_direction)
	trouser.set_meta("coverage_start_bone", start_bone_name)
	trouser.set_meta("coverage_end_bone", end_bone_name)
	trouser.set_meta("coverage_segment_length", segment_length)
	trouser.set_meta("coverage_direction", segment_direction)
	return trouser


func _create_bone_attachment(bone_name: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = bone_name + "Gear"
	attachment.bone_name = bone_name
	model_skeleton.add_child(attachment)
	return attachment


func _build_attached_shotgun() -> void:
	gun_visual = Node3D.new()
	gun_visual.name = "PumpShotgun"
	gun_rest_position = Vector3(0.04, 1.05, -0.16)
	gun_visual.position = gun_rest_position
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
	_setup_weapon_ik()

func _build_attached_pistol() -> void:
	pistol_visual = Node3D.new()
	pistol_visual.name = "ServicePistol"
	pistol_rest_position = gun_rest_position
	pistol_visual.position = pistol_rest_position
	pistol_visual.visible = false
	character_root.add_child(pistol_visual)
	var slide := _character_material(Color(0.055, 0.065, 0.068), 0.32, 0.72)
	var polymer := _character_material(Color(0.09, 0.105, 0.095), 0.82, 0.08)
	var sight := _character_material(Color(0.025, 0.032, 0.03), 0.42, 0.55)
	_add_weapon_box(pistol_visual, Vector3(0.115, 0.105, 0.31), Vector3(0.0, 0.025, -0.12), slide)
	_add_weapon_box(pistol_visual, Vector3(0.092, 0.085, 0.18), Vector3(0.0, -0.012, 0.12), polymer)
	var grip := _add_weapon_box(pistol_visual, Vector3(0.09, 0.19, 0.115), Vector3(0.0, -0.145, 0.075), polymer)
	grip.rotation.x = -0.16
	_add_weapon_box(pistol_visual, Vector3(0.025, 0.012, 0.035), Vector3(0.0, 0.085, -0.13), sight)
	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.022
	barrel_mesh.bottom_radius = 0.022
	barrel_mesh.height = 0.25
	barrel_mesh.radial_segments = 10
	barrel.mesh = barrel_mesh
	barrel.rotation.x = -PI * 0.5
	barrel.position = Vector3(0.0, 0.025, -0.34)
	barrel.material_override = sight
	pistol_visual.add_child(barrel)
	var muzzle := _add_weapon_box(pistol_visual, Vector3(0.13, 0.025, 0.035), Vector3(0.0, 0.015, -0.28), sight)
	muzzle.name = "PistolFrontSight"

func _build_attached_pulse_rifle() -> void:
	pulse_rifle_visual = Node3D.new()
	pulse_rifle_visual.name = "EMPulseRifle"
	pulse_rifle_rest_position = gun_rest_position
	pulse_rifle_visual.position = pulse_rifle_rest_position
	pulse_rifle_visual.visible = false
	character_root.add_child(pulse_rifle_visual)

	var receiver := _character_material(Color(0.035, 0.075, 0.095), 0.34, 0.78)
	var polymer := _character_material(Color(0.065, 0.12, 0.14), 0.70, 0.22)
	var emitter := _character_material(Color(0.16, 0.88, 0.96), 0.22, 0.45)
	var dark := _character_material(Color(0.018, 0.028, 0.036), 0.30, 0.68)

	_add_weapon_box(pulse_rifle_visual, Vector3(0.16, 0.17, 0.68), Vector3(0.0, 0.015, 0.02), receiver)
	_add_weapon_box(pulse_rifle_visual, Vector3(0.13, 0.13, 0.34), Vector3(0.0, -0.025, 0.37), polymer)
	_add_weapon_box(pulse_rifle_visual, Vector3(0.12, 0.19, 0.17), Vector3(0.0, -0.14, 0.13), dark)
	_add_weapon_box(pulse_rifle_visual, Vector3(0.20, 0.055, 0.42), Vector3(0.0, 0.11, -0.20), dark)
	_add_weapon_box(pulse_rifle_visual, Vector3(0.045, 0.045, 0.48), Vector3(0.0, 0.13, -0.23), emitter)
	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.034
	barrel_mesh.bottom_radius = 0.034
	barrel_mesh.height = 0.76
	barrel_mesh.radial_segments = 12
	barrel.mesh = barrel_mesh
	barrel.rotation.x = -PI * 0.5
	barrel.position = Vector3(0.0, 0.025, -0.58)
	barrel.material_override = receiver
	pulse_rifle_visual.add_child(barrel)
	for coil_z in [-0.26, -0.48]:
		var coil := MeshInstance3D.new()
		var coil_mesh := TorusMesh.new()
		coil_mesh.inner_radius = 0.055
		coil_mesh.outer_radius = 0.075
		coil.mesh = coil_mesh
		coil.rotation.x = PI * 0.5
		coil.position = Vector3(0.0, 0.025, coil_z)
		coil.material_override = emitter
		pulse_rifle_visual.add_child(coil)
	_add_weapon_box(pulse_rifle_visual, Vector3(0.13, 0.045, 0.07), Vector3(0.0, 0.025, -0.98), emitter)
	var sight := _add_weapon_box(pulse_rifle_visual, Vector3(0.045, 0.09, 0.065), Vector3(0.0, 0.13, -0.02), emitter)
	sight.name = "PulseSight"

func _build_attached_knife() -> void:
	knife_visual = Node3D.new()
	knife_visual.name = "TacticalKnife"
	knife_visual.position = knife_rest_position
	knife_visual.visible = false
	character_root.add_child(knife_visual)

	var blade_material := _character_material(Color(0.62, 0.70, 0.76), 0.24, 0.82)
	var edge_material := _character_material(Color(0.88, 0.92, 0.94), 0.20, 0.88)
	var grip_material := _character_material(Color(0.035, 0.052, 0.055), 0.78, 0.12)
	var guard_material := _character_material(Color(0.16, 0.20, 0.22), 0.30, 0.78)

	# Compact service knife: rubber grip, crossguard, steel blade and bright edge.
	var grip := _add_weapon_box(knife_visual, Vector3(0.075, 0.085, 0.22), Vector3(0.0, -0.005, 0.105), grip_material)
	grip.rotation.x = -0.12
	_add_weapon_box(knife_visual, Vector3(0.16, 0.045, 0.055), Vector3(0.0, 0.025, -0.035), guard_material)
	_add_weapon_box(knife_visual, Vector3(0.082, 0.035, 0.30), Vector3(0.0, 0.035, -0.205), blade_material)
	_add_weapon_box(knife_visual, Vector3(0.012, 0.012, 0.27), Vector3(-0.028, 0.055, -0.205), edge_material)
	_add_weapon_box(knife_visual, Vector3(0.085, 0.055, 0.045), Vector3(0.0, 0.0, 0.235), guard_material)
	var pommel := _add_character_sphere(knife_visual, Vector3(0.0, 0.0, 0.245), Vector3(0.09, 0.07, 0.06), guard_material)
	pommel.name = "KnifePommel"

func _add_weapon_box(parent: Node3D, size: Vector3, offset: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = offset
	part.material_override = material
	parent.add_child(part)
	return part

func _setup_weapon_ik() -> void:
	if not is_instance_valid(model_skeleton) or not is_instance_valid(gun_visual):
		return

	# Hand targets are fixed to the gun, so they stay aligned while the
	# character turns, walks, runs and the shotgun recoils.
	var right_hand_target := Node3D.new()
	right_hand_target.name = "ShotgunTriggerHandTarget"
	right_hand_target.position = gun_rest_position + Vector3(0.0, -0.12, 0.08)
	character_root.add_child(right_hand_target)
	weapon_ik_targets.append(right_hand_target)

	var left_hand_target := Node3D.new()
	left_hand_target.name = "ShotgunPumpHandTarget"
	left_hand_target.position = gun_rest_position + Vector3(0.0, -0.065, -0.32)
	character_root.add_child(left_hand_target)
	weapon_ik_targets.append(left_hand_target)

	_create_weapon_ik_chain("RightArm", "RightHand", right_hand_target, "RightWeaponIK")
	_create_weapon_ik_chain("LeftArm", "LeftHand", left_hand_target, "LeftWeaponIK")


func _create_weapon_ik_chain(root_bone: String, tip_bone: String, target: Node3D, node_name: String) -> void:
	if not is_instance_valid(model_skeleton):
		return
	if model_skeleton.find_bone(root_bone) < 0 or model_skeleton.find_bone(tip_bone) < 0:
		push_warning("Weapon IK bone missing: " + root_bone + " -> " + tip_bone)
		return

	var ik := SkeletonIK3D.new()
	ik.name = node_name
	ik.root_bone = root_bone
	ik.tip_bone = tip_bone
	ik.target_node = target.get_path()
	ik.override_tip_basis = false
	ik.max_iterations = 18
	ik.min_distance = 0.012
	model_skeleton.add_child(ik)
	weapon_ik_nodes.append(ik)
	ik.start()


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
	var is_moving := horizontal_speed > 0.12
	var desired_animation := "run" if (is_sprinting or dodge_timer > 0.0) and is_moving else "walk"

	if is_instance_valid(model_animation_player):
		if not is_moving:
			# Stop the old slow shuffle at rest. Hold a single supported walk pose
			# instead of endlessly cycling a walking animation while standing still.
			if active_model_animation != "idle_pose":
				if model_animation_player.has_animation("walk"):
					model_animation_player.play("walk")
					var walk_clip := model_animation_player.get_animation("walk")
					model_animation_player.seek(walk_clip.length * 0.25, true)
					model_animation_player.pause()
				active_model_animation = "idle_pose"
		else:
			if desired_animation != active_model_animation:
				if model_animation_player.has_animation(desired_animation):
					model_animation_player.play(desired_animation, 0.22)
				active_model_animation = desired_animation
			var reference_speed := move_speed * (1.5 if desired_animation == "run" else 1.0)
			model_animation_player.speed_scale = clampf(horizontal_speed / maxf(reference_speed, 0.1), 0.78, 1.18)

	# Do not add a second artificial vertical bob on top of the imported gait.
	# The skeleton animation already supplies the body's natural movement.
	if is_instance_valid(model_instance):
		model_instance.position.y = 0.0


func stop_locomotion_animation() -> void:
	# The AnimationPlayer is a child node and keeps running after the character
	# physics/process callbacks are disabled. Freeze it on a neutral standing
	# pose so the survivor never appears to keep walking on the result screen.
	velocity = Vector3.ZERO
	is_sprinting = false
	jump_buffer_timer = 0.0
	vault_pose_timer = 0.0
	dodge_timer = 0.0
	dodge_pose_timer = 0.0
	dodge_cooldown_timer = 0.0
	_set_crouched(false)
	_apply_posture_visual()
	if is_instance_valid(model_animation_player):
		if model_animation_player.has_animation("walk"):
			model_animation_player.play("walk")
			var walk_clip := model_animation_player.get_animation("walk")
			model_animation_player.seek(walk_clip.length * 0.25, true)
			model_animation_player.pause()
		else:
			model_animation_player.stop()
		active_model_animation = "idle_pose"
	if is_instance_valid(model_instance):
		model_instance.position.y = 0.0


func _add_shotgun_box(size: Vector3, offset: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = offset
	part.material_override = material
	gun_visual.add_child(part)


func _get_active_weapon_visual() -> Node3D:
	if current_weapon == "pulse_rifle":
		return pulse_rifle_visual
	if current_weapon == "pistol":
		return pistol_visual
	if current_weapon == "knife":
		return knife_visual
	return gun_visual

func _get_active_weapon_rest_position() -> Vector3:
	if current_weapon == "pulse_rifle":
		return pulse_rifle_rest_position
	if current_weapon == "pistol":
		return pistol_rest_position
	if current_weapon == "knife":
		return knife_rest_position
	return gun_rest_position

func get_active_ammo() -> int:
	if current_weapon == "knife":
		return 0
	if current_weapon == "pulse_rifle":
		return pulse_rifle_ammo
	return pistol_ammo if current_weapon == "pistol" else ammo

func get_active_reserve_ammo() -> int:
	if current_weapon == "knife":
		return 0
	if current_weapon == "pulse_rifle":
		return pulse_rifle_reserve_ammo
	return pistol_reserve_ammo if current_weapon == "pistol" else reserve_ammo

func get_active_weapon_name() -> String:
	if current_weapon == "knife":
		return "小刀"
	if current_weapon == "pulse_rifle":
		return "電磁步槍"
	return "手槍" if current_weapon == "pistol" else "散彈槍"

func switch_weapon(weapon_id: String) -> void:
	if weapon_id not in ["shotgun", "pistol", "knife", "pulse_rifle"] or weapon_id == current_weapon:
		return
	if weapon_id == "pulse_rifle" and not has_pulse_rifle:
		_report_reload_result("尚未取得電磁步槍")
		return
	if is_reloading or is_switching_weapon:
		_report_reload_result("目前無法切換武器")
		return
	is_switching_weapon = true
	var old_visual := _get_active_weapon_visual()
	var old_rest := _get_active_weapon_rest_position()
	if not is_instance_valid(old_visual):
		_complete_weapon_switch(weapon_id)
		return
	var lower_tween := create_tween()
	lower_tween.tween_property(old_visual, "position", old_rest + Vector3(0.0, -0.22, 0.12), 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	lower_tween.parallel().tween_property(old_visual, "rotation", Vector3(-0.18, 0.0, 0.0), 0.14)
	lower_tween.finished.connect(_complete_weapon_switch.bind(weapon_id))

func _complete_weapon_switch(weapon_id: String) -> void:
	if not is_inside_tree():
		return
	current_weapon = weapon_id
	if is_instance_valid(gun_visual):
		gun_visual.visible = current_weapon == "shotgun"
	if is_instance_valid(pistol_visual):
		pistol_visual.visible = current_weapon == "pistol"
	if is_instance_valid(knife_visual):
		knife_visual.visible = current_weapon == "knife"
	if is_instance_valid(pulse_rifle_visual):
		pulse_rifle_visual.visible = current_weapon == "pulse_rifle"
	_update_weapon_hand_targets()
	var new_visual := _get_active_weapon_visual()
	var new_rest := _get_active_weapon_rest_position()
	if not is_instance_valid(new_visual):
		_on_weapon_raise_finished()
		return
	new_visual.position = new_rest + Vector3(0.0, -0.22, 0.12)
	new_visual.rotation = Vector3(-0.18, 0.0, 0.0)
	var raise_tween := create_tween()
	raise_tween.tween_property(new_visual, "position", new_rest, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	raise_tween.parallel().tween_property(new_visual, "rotation", Vector3.ZERO, 0.17).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	raise_tween.finished.connect(_on_weapon_raise_finished)

func _on_weapon_raise_finished() -> void:
	is_switching_weapon = false
	fire_cooldown = 0.25
	_report_reload_result("已切換：%s" % get_active_weapon_name())

func _update_weapon_hand_targets() -> void:
	if weapon_ik_targets.size() < 2:
		return
	if current_weapon == "knife":
		weapon_ik_targets[0].position = knife_rest_position + Vector3(0.0, -0.10, 0.09)
		if weapon_ik_nodes.size() >= 2 and weapon_ik_nodes[1].is_running():
			weapon_ik_nodes[1].stop()
		return

	if weapon_ik_nodes.size() >= 2 and not weapon_ik_nodes[1].is_running():
		weapon_ik_nodes[1].start()
	if current_weapon == "pistol":
		weapon_ik_targets[0].position = pistol_rest_position + Vector3(0.0, -0.10, 0.035)
		weapon_ik_targets[1].position = pistol_rest_position + Vector3(0.0, -0.075, -0.15)
	elif current_weapon == "pulse_rifle":
		weapon_ik_targets[0].position = pulse_rifle_rest_position + Vector3(0.0, -0.12, 0.08)
		weapon_ik_targets[1].position = pulse_rifle_rest_position + Vector3(0.0, -0.065, -0.34)
	else:
		weapon_ik_targets[0].position = gun_rest_position + Vector3(0.0, -0.12, 0.08)
		weapon_ik_targets[1].position = gun_rest_position + Vector3(0.0, -0.065, -0.32)

func request_fire() -> void:
	if fire_cooldown <= 0.0 and not is_reloading and not is_switching_weapon:
		_fire_weapon()

func _fire_weapon() -> void:
	if is_switching_weapon or is_reloading:
		return
	if current_weapon == "knife":
		_perform_knife_attack()
		return
	fire_cooldown = 0.72 if current_weapon == "shotgun" else (0.42 if current_weapon == "pulse_rifle" else 0.34)
	if get_active_ammo() <= 0:
		_report_reload_result("沒有子彈 — 按 R 換彈")
		return
	if current_weapon == "pistol":
		pistol_ammo -= 1
	elif current_weapon == "pulse_rifle":
		pulse_rifle_ammo -= 1
	else:
		ammo -= 1
	shots_fired += 1
	var trace_target_name := "manual"
	if is_instance_valid(game_manager) and bool(game_manager.get("autopilot_enabled")):
		var trace_target := game_manager.get("autopilot_combat_target") as Node3D
		if is_instance_valid(trace_target):
			trace_target_name = String(trace_target.name)
	_trace_autopilot_attack("ATTACK_FIRE", "target=%s weapon=%s ammo_after=%d shot=%d" % [trace_target_name, current_weapon, get_active_ammo(), shots_fired])
	var camera := get_viewport().get_camera_3d()
	if camera:
		var screen_center := get_viewport().get_visible_rect().size * 0.5
		var ray_origin := camera.project_ray_origin(screen_center)
		var aim_direction := camera.project_ray_normal(screen_center)
		var active_visual := _get_active_weapon_visual()
		var muzzle_local := Vector3(0.0, 0.025, -0.99) if current_weapon == "shotgun" else (Vector3(0.0, 0.025, -0.94) if current_weapon == "pulse_rifle" else Vector3(0.0, 0.025, -0.43))
		var muzzle_position := active_visual.to_global(muzzle_local) if is_instance_valid(active_visual) else ray_origin
		var center_impact := ray_origin + aim_direction * SHOT_RANGE
		var damage_by_enemy: Dictionary = {}
		var enemy_targets: Dictionary = {}
		var headshot_by_enemy: Dictionary = {}
		var weakpoint_multiplier_by_enemy: Dictionary = {}
		var weakpoint_hit_this_shot := false
		var enemy_impact_positions: Array[Vector3] = []
		var world_impact_positions: Array[Vector3] = []
		var visible_tracer_ends: Array[Vector3] = []
		last_shot_hit_count = 0
		last_shot_headshot_count = 0
		var assisted_target := _find_aim_assist_target(ray_origin, aim_direction)
		if current_weapon == "shotgun":
			if is_instance_valid(assisted_target):
				var assisted_id := assisted_target.get_instance_id()
				damage_by_enemy[assisted_id] = 6
				enemy_targets[assisted_id] = assisted_target
				enemy_impact_positions.append(assisted_target.global_position + Vector3.UP * 0.95)
			for pellet_index in range(9):
				var pellet_direction := aim_direction
				if pellet_index > 0:
					var crouch_stability := CROUCH_SHOT_SPREAD_MULTIPLIER if is_crouching else 1.0
					var spread_x := randf_range(-0.075, 0.075) * crouch_stability
					var spread_y := randf_range(-0.075, 0.075) * crouch_stability
					pellet_direction = (aim_direction + camera.global_basis.x * spread_x + camera.global_basis.y * spread_y).normalized()
				var pellet_end := ray_origin + pellet_direction * SHOT_RANGE
				var query := PhysicsRayQueryParameters3D.create(ray_origin, pellet_end)
				query.exclude = [get_rid()]
				query.collision_mask = 1
				var hit := get_world_3d().direct_space_state.intersect_ray(query)
				if not hit.is_empty():
					pellet_end = hit.get("position", pellet_end)
					var collider := hit.get("collider") as Node
					if collider != null and collider.is_in_group("infected") and _is_aim_assist_targetable(collider as Node3D):
						var target_id := collider.get_instance_id()
						damage_by_enemy[target_id] = int(damage_by_enemy.get(target_id, 0)) + 1
						enemy_targets[target_id] = collider
						var hit_height := float(hit.get("position", pellet_end).y) - (collider as Node3D).global_position.y
						if hit_height >= 1.82:
							headshot_by_enemy[target_id] = true
						if enemy_impact_positions.size() < 4:
							enemy_impact_positions.append(pellet_end)
					elif world_impact_positions.size() < 3:
						world_impact_positions.append(pellet_end)
				if pellet_index == 0:
					center_impact = pellet_end
				elif pellet_index in [2, 4, 6, 8]:
					visible_tracer_ends.append(pellet_end)
		else:
			var precision_query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + aim_direction * SHOT_RANGE)
			precision_query.exclude = [get_rid()]
			precision_query.collision_mask = 1
			var precision_hit := get_world_3d().direct_space_state.intersect_ray(precision_query)
			var precision_damage := 12 if current_weapon == "pulse_rifle" else 6
			var precision_collider := precision_hit.get("collider") as Node if not precision_hit.is_empty() else null
			var precision_target: Node3D = null
			if precision_collider != null and precision_collider.is_in_group("infected") and _is_aim_assist_targetable(precision_collider as Node3D):
				precision_target = precision_collider as Node3D
			elif is_instance_valid(assisted_target):
				# If the center ray clips a nearby prop, keep the verified aim-assist
				# target. _find_aim_assist_target has already checked a clear line of
				# sight to this enemy, so this cannot shoot through a blocking wall.
				precision_target = assisted_target
			if is_instance_valid(precision_target):
				var precision_target_id := precision_target.get_instance_id()
				damage_by_enemy[precision_target_id] = precision_damage
				enemy_targets[precision_target_id] = precision_target
				if precision_target == precision_collider and not precision_hit.is_empty():
					center_impact = precision_hit.get("position", center_impact)
				else:
					center_impact = precision_target.global_position + Vector3.UP * 0.95
				var precision_hit_height := center_impact.y - precision_target.global_position.y
				if precision_hit_height >= 1.82:
					headshot_by_enemy[precision_target_id] = true
				if current_weapon == "pulse_rifle" and precision_target.has_method("is_weakpoint_hit") and bool(precision_target.call("is_weakpoint_hit", center_impact)):
					weakpoint_multiplier_by_enemy[precision_target_id] = 2.0
				enemy_impact_positions.append(center_impact)
			elif not precision_hit.is_empty():
				center_impact = precision_hit.get("position", center_impact)
				world_impact_positions.append(center_impact)
		for target_id in damage_by_enemy.keys():
			var target := enemy_targets[target_id] as QZInfected
			if is_instance_valid(target):
				_browser_diagnostic_checkpoint("player.attack:before_apply_weapon_damage")
				var is_headshot := bool(headshot_by_enemy.get(target_id, false))
				var final_damage := int(damage_by_enemy[target_id])
				if is_headshot:
					final_damage *= 2
				var weakpoint_multiplier := float(weakpoint_multiplier_by_enemy.get(target_id, 1.0))
				if weakpoint_multiplier > 1.0 and not is_headshot:
					final_damage = roundi(float(final_damage) * weakpoint_multiplier)
				var actual_damage := _apply_weapon_damage(target, final_damage, is_headshot)
				_browser_diagnostic_checkpoint("player.attack:after_apply_weapon_damage")
				if actual_damage > 0:
					last_shot_hit_count += 1
					if is_headshot:
						last_shot_headshot_count += 1
					if weakpoint_multiplier > 1.0 and not is_headshot:
						weakpoint_hit_this_shot = true
					_trace_autopilot_attack("ATTACK_HIT", "target=%s damage=%d headshot=%s health_after=%d" % [
						String(target.name), actual_damage, str(is_headshot), target.health
					])
				else:
					_trace_autopilot_attack("ATTACK_BLOCKED", "target=%s; damage rejected; health=%d" % [String(target.name), target.health])
		if last_shot_hit_count > 0:
			shots_hit += 1
			_trace_autopilot_attack("ATTACK_RESULT", "hit_count=%d headshots=%d" % [last_shot_hit_count, last_shot_headshot_count])
			var hit_feedback := "爆頭！傷害加倍" if last_shot_headshot_count > 0 else ("Ω 核心弱點命中！電磁傷害加倍" if weakpoint_hit_this_shot else "命中感染者！")
			_report_reload_result(hit_feedback)
			_notify_hit_marker(last_shot_headshot_count > 0)
		else:
			_trace_autopilot_attack("ATTACK_MISS", "weapon=%s; center impact=(%.2f,%.2f,%.2f)" % [current_weapon, center_impact.x, center_impact.y, center_impact.z])
		for impact_position in enemy_impact_positions:
			_spawn_impact_flash(impact_position, true, last_shot_headshot_count > 0)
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

func _trace_autopilot_attack(event_name: String, details: String) -> void:
	if not is_instance_valid(game_manager) or not bool(game_manager.get("autopilot_enabled")):
		return
	if game_manager.has_method("_autopilot_log"):
		game_manager.call("_autopilot_log", event_name, details)


func _notify_hit_marker(headshot: bool) -> void:
	if not is_instance_valid(game_manager):
		return
	var hud := game_manager.get("hud") as Control
	if is_instance_valid(hud) and hud.has_method("show_hit_marker"):
		hud.call("show_hit_marker", headshot)


func _perform_knife_attack() -> void:
	# A knife is a short-range melee weapon: no ammo and no long-range aim assist.
	fire_cooldown = 0.58
	last_shot_hit_count = 0
	_trace_autopilot_attack("ATTACK_FIRE", "weapon=knife")
	var slash_tween := create_tween()
	slash_tween.tween_property(knife_visual, "rotation:z", -0.95, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	slash_tween.tween_property(knife_visual, "rotation:z", 0.82, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	slash_tween.tween_property(knife_visual, "rotation:z", 0.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	var attack_origin := global_position + Vector3.UP * 1.02
	var forward := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, rotation.y)
	var nearest_enemy: Node3D = null
	var nearest_distance := 1.95
	for candidate in get_tree().get_nodes_in_group("infected"):
		var enemy := candidate as Node3D
		if not is_instance_valid(enemy) or bool(enemy.get("is_dying")):
			continue
		var to_enemy := enemy.global_position + Vector3.UP * 0.92 - attack_origin
		var horizontal := Vector3(to_enemy.x, 0.0, to_enemy.z)
		var distance := horizontal.length()
		if distance < 0.35 or distance > nearest_distance:
			continue
		if forward.dot(horizontal.normalized()) < 0.35:
			continue
		var target_point := enemy.global_position + Vector3.UP * 0.92
		var query := PhysicsRayQueryParameters3D.create(attack_origin, target_point)
		query.exclude = [get_rid()]
		query.collision_mask = 1
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.get("collider") != enemy:
			continue
		nearest_enemy = enemy
		nearest_distance = distance

	if is_instance_valid(nearest_enemy):
		var actual_damage := _apply_weapon_damage(nearest_enemy, 7, false)
		if actual_damage > 0:
			_trace_autopilot_attack("ATTACK_HIT", "target=%s damage=%d weapon=knife" % [String(nearest_enemy.name), actual_damage])
			last_shot_hit_count = 1
			shots_hit += 1
			_spawn_impact_flash(nearest_enemy.global_position + Vector3.UP * 1.0, true)
			_play_3d_sound(hit_sound_stream, nearest_enemy.global_position + Vector3.UP * 0.9, -5.0, 20.0)
			_notify_hit_marker(false)
			_report_reload_result("小刀命中！")
		else:
			_trace_autopilot_attack("ATTACK_BLOCKED", "target=%s; knife damage rejected" % String(nearest_enemy.name))
	else:
		_trace_autopilot_attack("ATTACK_MISS", "weapon=knife target_distance_limit=1.95")
		_report_reload_result("小刀揮空 — 靠近感染者再攻擊")
	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")


func _is_aim_assist_targetable(enemy: Node3D) -> bool:
	var infected := enemy as QZInfected
	if not is_instance_valid(infected) or infected.is_dying or infected.health <= 0:
		return false
	# Never let aim assist consume a shot on a boss that the chapter has not unlocked.
	if infected.is_boss and not infected.boss_unlocked:
		return false
	return true


func _browser_diagnostic_checkpoint(label: String) -> void:
	if not OS.has_feature("web"):
		return
	var encoded_label := JSON.stringify(label)
	JavaScriptBridge.eval("window.QZDiag && window.QZDiag.checkpoint(%s)" % encoded_label, true)


func _apply_weapon_damage(target: Node3D, damage: int, headshot: bool = false) -> int:
	_browser_diagnostic_checkpoint("player.damage:begin")
	var infected := target as QZInfected
	if not is_instance_valid(infected) or not _is_aim_assist_targetable(infected):
		_browser_diagnostic_checkpoint("player.damage:target_rejected")
		return 0
	var health_before := infected.health
	_browser_diagnostic_checkpoint("player.damage:before_typed_take_hit")
	infected.take_hit(damage, headshot)
	_browser_diagnostic_checkpoint("player.damage:after_typed_take_hit")
	if not is_instance_valid(infected):
		_browser_diagnostic_checkpoint("player.damage:target_freed_after_hit")
		return health_before
	var health_after := infected.health
	_browser_diagnostic_checkpoint("player.damage:after_typed_health_read")
	return maxi(0, health_before - health_after)


func _find_aim_assist_target(ray_origin: Vector3, aim_direction: Vector3) -> Node3D:
	var nearest_target: Node3D = null
	var nearest_distance := SHOT_RANGE
	var world_state := get_world_3d().direct_space_state

	for candidate in get_tree().get_nodes_in_group("infected"):
		var enemy := candidate as Node3D
		if not _is_aim_assist_targetable(enemy):
			continue

		var target_point := enemy.global_position + Vector3.UP * 0.95
		var to_target := target_point - ray_origin
		var along_ray := to_target.dot(aim_direction)
		if along_ray < 0.5 or along_ray > nearest_distance:
			continue

		var closest_point := ray_origin + aim_direction * along_ray
		var miss_distance := closest_point.distance_to(target_point)
		if miss_distance > 1.4:
			continue

		# Do not let aim assist shoot through a wall, door, or another solid prop.
		var sight_query := PhysicsRayQueryParameters3D.create(ray_origin, target_point)
		sight_query.exclude = [get_rid()]
		sight_query.collision_mask = 1
		var sight_hit := world_state.intersect_ray(sight_query)
		if not sight_hit.is_empty() and sight_hit.get("collider") != enemy:
			continue

		nearest_target = enemy
		nearest_distance = along_ray

	return nearest_target


func _get_effect_parent() -> Node:
	# current_scene can be unset in embedded/test/browser startup paths.
	var scene := get_tree().current_scene
	if is_instance_valid(scene):
		return scene
	return get_tree().root


func _spawn_pellet_tracer(start_position: Vector3, end_position: Vector3) -> void:
	if _is_browser_runtime():
		return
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
	_get_effect_parent().add_child(tracer)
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
	if _is_browser_runtime() or stream == null or not is_inside_tree():
		return
	var audio := AudioStreamPlayer3D.new()
	audio.stream = stream
	audio.volume_db = volume
	audio.max_distance = distance
	_get_effect_parent().add_child(audio)
	audio.global_position = source_position
	audio.finished.connect(audio.queue_free)
	audio.play()

func _play_shot_effects(muzzle_position: Vector3, impact_position: Vector3) -> void:
	if _is_browser_runtime():
		# WebGL avoids transient emissive meshes, transparent tracers and dynamic
		# point lights for every shot. Keep only the low-cost weapon recoil.
		_play_weapon_recoil()
		return
	# The electromagnetic rifle gets a distinct cyan pulse instead of the conventional warm muzzle flash.
	var pulse_shot := current_weapon == "pulse_rifle"
	var flash := MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.16
	flash_mesh.height = 0.32
	flash.name = "ShotMuzzleFlash"
	flash.mesh = flash_mesh
	var flash_material := StandardMaterial3D.new()
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_material.albedo_color = Color(0.42, 0.94, 1.0) if pulse_shot else Color(1.0, 0.78, 0.32)
	flash_material.emission_enabled = true
	flash_material.emission = Color(0.08, 0.78, 1.0) if pulse_shot else Color(1.0, 0.48, 0.08)
	flash_material.emission_energy_multiplier = 3.0
	flash.material_override = flash_material
	get_tree().current_scene.add_child(flash)
	flash.global_position = muzzle_position
	flash.scale = Vector3(1.0, 0.75, 1.45)
	var flash_tween := create_tween()
	flash_tween.tween_property(flash, "scale", Vector3.ZERO, 0.14)
	flash_tween.finished.connect(flash.queue_free)

	var muzzle_light := OmniLight3D.new()
	muzzle_light.light_color = Color(0.10, 0.82, 1.0) if pulse_shot else Color(1.0, 0.56, 0.22)
	muzzle_light.light_energy = 2.6
	muzzle_light.omni_range = 2.8
	get_tree().current_scene.add_child(muzzle_light)
	muzzle_light.global_position = muzzle_position
	var light_tween := create_tween()
	light_tween.tween_property(muzzle_light, "light_energy", 0.0, 0.14)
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
		tracer_material.albedo_color = Color(0.48, 0.96, 1.0, 0.94) if pulse_shot else Color(1.0, 0.88, 0.48, 0.9)
		tracer_material.emission_enabled = true
		tracer_material.emission = Color(0.08, 0.82, 1.0) if pulse_shot else Color(1.0, 0.63, 0.19)
		tracer_material.emission_energy_multiplier = 2.2
		tracer.material_override = tracer_material
		get_tree().current_scene.add_child(tracer)
		tracer.global_position = (muzzle_position + impact_position) * 0.5
		tracer.look_at(impact_position, Vector3.UP)
		var tracer_tween := create_tween()
		tracer_tween.tween_property(tracer_material, "albedo_color", Color(1.0, 0.88, 0.48, 0.0), 0.18)
		tracer_tween.finished.connect(tracer.queue_free)

	_play_weapon_recoil()


func _play_weapon_recoil() -> void:
	var active_weapon_visual := _get_active_weapon_visual()
	var active_rest := _get_active_weapon_rest_position()
	if is_instance_valid(active_weapon_visual):
		var recoil_amount := 0.18 * (0.72 if is_crouching else 1.0)
		var recoil_tween := create_tween()
		recoil_tween.tween_property(active_weapon_visual, "position", active_rest + Vector3(0.0, 0.0, recoil_amount), 0.055)
		recoil_tween.tween_property(active_weapon_visual, "position", active_rest, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if current_weapon == "shotgun" and is_instance_valid(pump_handle):
		var pump_tween := create_tween()
		pump_tween.tween_property(pump_handle, "position", Vector3(0.0, -0.065, -0.24), 0.075)
		pump_tween.tween_property(pump_handle, "position", Vector3(0.0, -0.065, -0.40), 0.15)


func _spawn_impact_flash(position: Vector3, hit_enemy: bool, headshot: bool = false) -> void:
	if _is_browser_runtime():
		return
	var impact := MeshInstance3D.new()
	var impact_mesh := SphereMesh.new()
	impact_mesh.radius = 0.11 if headshot else (0.075 if hit_enemy else 0.045)
	impact_mesh.height = impact_mesh.radius * 2.0
	impact.mesh = impact_mesh
	var impact_material := StandardMaterial3D.new()
	impact_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	impact_material.albedo_color = Color(1.0, 0.78, 0.16) if headshot else (Color(1.0, 0.24, 0.12) if hit_enemy else Color(1.0, 0.78, 0.3))
	impact_material.emission_enabled = true
	impact_material.emission = impact_material.albedo_color
	impact_material.emission_energy_multiplier = 3.2 if headshot else 2.5
	impact.material_override = impact_material
	get_tree().current_scene.add_child(impact)
	impact.global_position = position
	var impact_tween := create_tween()
	impact_tween.tween_property(impact, "scale", Vector3.ZERO, 0.12)
	impact_tween.finished.connect(impact.queue_free)

func reload_weapon() -> void:
	if is_reloading or is_switching_weapon:
		return
	if current_weapon == "knife":
		_report_reload_result("小刀不需要裝填")
		return
	if current_weapon == "pulse_rifle":
		if pulse_rifle_ammo >= 12:
			_report_reload_result("電磁步槍電池已滿")
			return
		if pulse_rifle_reserve_ammo <= 0:
			_report_reload_result("沒有電磁步槍能量匣")
			return
		is_reloading = true
		_play_reload_animation()
		_report_reload_result("更換電磁能量匣…")
		await get_tree().create_timer(0.95).timeout
		if not is_inside_tree():
			return
		var loaded_pulse := mini(12 - pulse_rifle_ammo, pulse_rifle_reserve_ammo)
		pulse_rifle_ammo += loaded_pulse
		pulse_rifle_reserve_ammo -= loaded_pulse
		is_reloading = false
		_report_reload_result("電磁步槍裝填 +%d" % loaded_pulse)
		return
	if current_weapon == "pistol":
		if pistol_ammo >= 12:
			_report_reload_result("手槍彈匣已滿")
			return
		if pistol_reserve_ammo <= 0:
			_report_reload_result("沒有手槍備用彈藥")
			return
		is_reloading = true
		_play_reload_animation()
		_report_reload_result("更換手槍彈匣…")
		await get_tree().create_timer(0.82).timeout
		if not is_inside_tree():
			return
		var loaded_pistol := mini(12 - pistol_ammo, pistol_reserve_ammo)
		pistol_ammo += loaded_pistol
		pistol_reserve_ammo -= loaded_pistol
		is_reloading = false
		_report_reload_result("手槍裝填 +%d" % loaded_pistol)
		return
	if ammo >= 6:
		_report_reload_result("散彈槍彈倉已滿")
		return
	if reserve_ammo <= 0:
		_report_reload_result("沒有散彈")
		return
	is_reloading = true
	_play_reload_animation()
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
		_report_reload_result("裝填散彈  %d / 6" % ammo)
	is_reloading = false
	if loaded > 0:
		_report_reload_result("散彈裝填 +%d" % loaded)
	elif reserve_ammo <= 0:
		_report_reload_result("沒有散彈")
	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")

func _play_reload_animation() -> void:
	var active_visual := _get_active_weapon_visual()
	if not is_instance_valid(active_visual):
		return
	var rest_position := _get_active_weapon_rest_position()
	var tween := create_tween()
	tween.tween_property(active_visual, "position", rest_position + Vector3(0.0, -0.20, 0.12), 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(active_visual, "rotation", Vector3(-0.16, 0.035, 0.0), 0.18)
	tween.tween_property(active_visual, "position", rest_position, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(active_visual, "rotation", Vector3.ZERO, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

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
	if supply_type == "pistol_ammo":
		if pistol_reserve_ammo >= 72:
			_report_reload_result("PISTOL AMMO FULL")
			return false
		var pistol_added: int = mini(amount, 72 - pistol_reserve_ammo)
		pistol_reserve_ammo += pistol_added
		_report_reload_result("手槍彈藥補給 +%d" % pistol_added)
		return true
	if supply_type == "pulse_rifle":
		if has_pulse_rifle:
			_report_reload_result("已經取得電磁步槍")
			return false
		has_pulse_rifle = true
		pulse_rifle_ammo = 12
		pulse_rifle_reserve_ammo = 36
		_report_reload_result("取得電磁步槍！背包中可切換使用")
		return true
	if supply_type == "acid_suit":
		if has_acid_suit:
			_report_reload_result("防腐蝕模組已裝備")
			return false
		has_acid_suit = true
		_apply_acid_suit_visual()
		_report_reload_result("防腐蝕模組已裝備！Ω 腐蝕液傷害降低 50%")
		return true
	return false

func _apply_acid_suit_visual() -> void:
	if not is_instance_valid(character_root) or is_instance_valid(character_root.get_node_or_null("AntiCorrosionModule")):
		return
	var module := Node3D.new()
	module.name = "AntiCorrosionModule"
	character_root.add_child(module)
	var shell := _character_material(Color(0.08, 0.20, 0.24), 0.38, 0.52)
	var glow := _character_material(Color(0.20, 0.90, 0.82), 0.25, 0.48)
	for side in [-1.0, 1.0]:
		_add_character_box(module, Vector3(0.075, 0.16, 0.10), Vector3(side * 0.22, 0.82, 0.12), shell)
		var status_light := _add_character_sphere(module, Vector3(side * 0.22, 0.86, 0.055), Vector3(0.045, 0.045, 0.025), glow)
		status_light.name = "SuitStatusLight"

func take_acid_damage(amount: int) -> void:
	var reduced_amount := roundi(float(amount) * (0.5 if has_acid_suit else 1.0))
	take_damage(maxi(1, reduced_amount))

func take_damage(amount: int) -> void:
	if health <= 0:
		return
	health = maxi(0, health - amount)
	if game_manager and game_manager.has_method("on_player_status_changed"):
		game_manager.call("on_player_status_changed")
	if health <= 0 and game_manager and game_manager.has_method("on_player_died"):
		game_manager.call("on_player_died")
