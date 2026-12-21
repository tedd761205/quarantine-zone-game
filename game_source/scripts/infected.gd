extends CharacterBody3D
class_name QZInfected

@export var variant: String = "shambler"
@export var health: int = 5
@export var move_speed: float = 1.45
@export var is_elite_commander: bool = false
@export var is_boss: bool = false
@export var boss_archetype: String = "ward"
@export_range(0, 2) var difficulty_id: int = 0

var player: CharacterBody3D
var game_manager: Node
var gravity: float = 9.8
var attack_timer: float = 0.0
var attack_windup: float = 0.0
var stagger_timer: float = 0.0
var walk_phase: float = 0.0
var is_dying: bool = false
var body_material: StandardMaterial3D
var visual_root: Node3D
var rigged_model_instance: Node3D
var rigged_animation_player: AnimationPlayer
var rigged_model_active: bool = false
var active_rigged_animation: String = ""
var head_pivot: Node3D
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var collision_shape: CollisionShape3D
var head_collision_shape: CollisionShape3D
var attack_warning_label: Label3D
var attack_visual_tween: Tween
var attack_animation_active: bool = false
var attack_warning_phase: float = 0.0
var attack_recovery_timer: float = 0.0
var rally_cooldown: float = 5.0
var rally_windup: float = 0.0
var rally_buff_timer: float = 0.0
var rally_buff_speed_multiplier: float = 1.0
var rally_buff_damage_multiplier: float = 1.0
var base_health: int = 0
var max_health: int = 0
var base_move_speed: float = 0.0
var base_attack_damage: int = 0
var pack_slot_index: int = 0
var pack_slot_total: int = 1
var runner_orbit_phase: float = 0.0
var pack_separation_refresh_timer: float = 0.0
var cached_pack_separation_vector: Vector3 = Vector3.ZERO
var obstacle_avoidance_refresh_timer: float = 0.0
var cached_obstacle_avoidance_input: Vector3 = Vector3.ZERO
var cached_obstacle_avoidance_direction: Vector3 = Vector3.ZERO
var obstacle_avoidance_side: float = 0.0
var obstacle_exclusion_refresh_timer: float = 0.0
var cached_obstacle_query_exclusions: Array[RID] = []
var obstacle_ray_query_count: int = 0
var browser_animation_lod_timer: float = 0.0
var browser_animation_active: bool = true
const PACK_SEPARATION_REFRESH_INTERVAL := 0.24
const PACK_OBSTACLE_REFRESH_INTERVAL := 0.30
const PACK_OBSTACLE_EXCLUSION_REFRESH_INTERVAL := 0.85
const PACK_OBSTACLE_LOOKAHEAD := 1.55
const PACK_OBSTACLE_ACTIVE_RADIUS := 16.0
const RUNNER_FLANK_ORBIT_SPEED := 0.78
const BROWSER_ANIMATION_LOD_INTERVAL := 0.40
const BROWSER_ANIMATION_ALWAYS_ACTIVE_DISTANCE := 3.8
var variant_mark: MeshInstance3D
var elite_badge_label: Label3D
var rally_warning_label: Label3D
var boss_unlocked: bool = false
var boss_phase: int = 1
var boss_attack_kind: String = ""
var boss_special_cycle: int = 0
var boss_slam_warning_ring: MeshInstance3D
var boss_acid_warning: MeshInstance3D
var boss_acid_pool: MeshInstance3D
var boss_acid_target: Vector3 = Vector3.ZERO
var boss_acid_pool_timer: float = 0.0
var boss_acid_tick_timer: float = 0.0
var boss_charge_direction: Vector3 = Vector3.ZERO
var boss_charge_timer: float = 0.0
var boss_charge_hit: bool = false
var hit_reaction_tween: Tween
var body_flash_tween: Tween
var death_tween: Tween
var death_cleanup_timer: float = -1.0
var headshot_callouts: Array[Label3D] = []
var headshot_callout_timers: Array[float] = []
var attack_animation_timer: float = 0.0
var base_body_color: Color = Color(0.43, 0.58, 0.47)
var attack_damage: int = 10
const RIGGED_ZOMBIE_MODEL_PATH := "res://assets/enemies/zombie-walker.glb"

func _ready() -> void:
	add_to_group("infected")
	var pack_members := get_tree().get_nodes_in_group("infected")
	pack_slot_index = maxi(0, pack_members.size() - 1)
	pack_slot_total = maxi(1, pack_members.size())
	# Stagger initial refreshes to avoid a crowd-query spike on one physics frame.
	pack_separation_refresh_timer = randf_range(0.0, PACK_SEPARATION_REFRESH_INTERVAL)
	obstacle_avoidance_refresh_timer = randf_range(0.0, PACK_OBSTACLE_REFRESH_INTERVAL)
	obstacle_exclusion_refresh_timer = randf_range(0.0, PACK_OBSTACLE_EXCLUSION_REFRESH_INTERVAL)
	browser_animation_lod_timer = randf_range(0.0, BROWSER_ANIMATION_LOD_INTERVAL)
	for member in pack_members:
		member.set("pack_slot_total", pack_slot_total)
	if is_instance_valid(game_manager) and game_manager.has_method("set_browser_startup_checkpoint"):
		game_manager.call("set_browser_startup_checkpoint", "infected." + String(name) + ":variant_setup:start")
	_apply_variant()
	if is_instance_valid(game_manager) and game_manager.has_method("set_browser_startup_checkpoint"):
		game_manager.call("set_browser_startup_checkpoint", "infected." + String(name) + ":variant_setup:complete")
	if is_boss:
		health = 110
		move_speed = 1.12
		attack_damage = 18
		if boss_archetype == "omega":
			health = 150
			move_speed = 1.28
			attack_damage = 16
			base_body_color = Color(0.15, 0.34, 0.39)
	base_health = health
	max_health = health
	base_move_speed = move_speed
	base_attack_damage = attack_damage
	apply_difficulty(difficulty_id)
	if is_instance_valid(game_manager) and game_manager.has_method("set_browser_startup_checkpoint"):
		game_manager.call("set_browser_startup_checkpoint", "infected." + String(name) + ":model_build:start")
	_build_infected_model()
	if is_instance_valid(game_manager) and game_manager.has_method("set_browser_startup_checkpoint"):
		game_manager.call("set_browser_startup_checkpoint", "infected." + String(name) + ":model_build:complete")

	collision_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.39 if variant != "brute" else 0.53
	capsule.height = 1.82 if variant != "brute" else 2.05
	collision_shape.shape = capsule
	collision_shape.position.y = capsule.height * 0.5
	add_child(collision_shape)

	# The head is a separate upper hit zone on the same enemy body. Ray hits
	# above the torso capsule can now be distinguished as precision headshots.
	head_collision_shape = CollisionShape3D.new()
	head_collision_shape.name = "HeadHitShape"
	var head_hit_shape := SphereShape3D.new()
	head_hit_shape.radius = 0.48 if variant == "brute" else 0.43
	head_collision_shape.shape = head_hit_shape
	head_collision_shape.position = Vector3(0.0, 1.78, 0.0)
	add_child(head_collision_shape)
	collision_layer = 1
	collision_mask = 1

func _apply_variant() -> void:
	match variant:
		"runner":
			health = 4
			move_speed = 2.55
			attack_damage = 9
			base_body_color = Color(0.65, 0.55, 0.38)
		"brute":
			health = 15
			move_speed = 1.12
			attack_damage = 22
			base_body_color = Color(0.40, 0.53, 0.48)
		_:
			health = 6
			move_speed = 1.48
			attack_damage = 11

func _get_difficulty_profile() -> Dictionary:
	match difficulty_id:
		1:
			return {"health": 1.28, "speed": 1.10, "damage": 1.18, "cooldown": 0.92}
		2:
			return {"health": 1.55, "speed": 1.20, "damage": 1.38, "cooldown": 0.82}
		_:
			return {"health": 1.0, "speed": 1.0, "damage": 1.0, "cooldown": 1.0}

func apply_difficulty(value: int) -> void:
	var health_ratio := 1.0
	if max_health > 0:
		health_ratio = clampf(float(health) / float(max_health), 0.0, 1.0)
	difficulty_id = clampi(value, 0, 2)
	var profile := _get_difficulty_profile()
	max_health = maxi(1, roundi(float(base_health) * float(profile["health"])))
	health = clampi(roundi(float(max_health) * health_ratio), 0, max_health)
	move_speed = base_move_speed * float(profile["speed"])
	attack_damage = maxi(1, roundi(float(base_attack_damage) * float(profile["damage"])))

func _build_infected_model() -> void:
	visual_root = Node3D.new()
	visual_root.name = "InfectedVisual"
	add_child(visual_root)

	if not _try_build_rigged_infected_model():
		_build_procedural_infected_model()
	else:
		_build_rigged_variant_identity()

	attack_warning_label = Label3D.new()
	attack_warning_label.name = "AttackWarning"
	attack_warning_label.text = "!!" if variant == "brute" else "!"
	attack_warning_label.font_size = 104
	attack_warning_label.pixel_size = 0.005
	attack_warning_label.outline_size = 10
	attack_warning_label.modulate = Color(1.0, 0.30, 0.08, 0.0)
	attack_warning_label.position = Vector3(0.0, 2.72, 0.0)
	attack_warning_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	attack_warning_label.visible = false
	visual_root.add_child(attack_warning_label)

	if is_elite_commander:
		var elite_material := _make_material(Color(0.43, 0.29, 0.13), 0.72, Color(0.30, 0.12, 0.025))
		var elite_head_anchor: Node3D = head_pivot if is_instance_valid(head_pivot) else rigged_model_instance
		if is_instance_valid(elite_head_anchor):
			var elite_crown_position := Vector3(0.0, 0.29, -0.15) if is_instance_valid(head_pivot) else Vector3(0.0, 1.78, -0.12)
			_add_box(elite_head_anchor, Vector3(0.34, 0.055, 0.045), elite_crown_position, elite_material)
		var badge := _add_box(visual_root, Vector3(0.20, 0.22, 0.05), Vector3(0.0, 1.20, -0.39), elite_material)
		badge.name = "EliteBadge"
		elite_badge_label = Label3D.new()
		elite_badge_label.name = "EliteBadgeLabel"
		elite_badge_label.text = "Ω" if boss_archetype == "omega" else ("BOSS" if is_boss else "ELITE")
		elite_badge_label.font_size = 58 if boss_archetype == "omega" else (46 if is_boss else 42)
		elite_badge_label.pixel_size = 0.0045
		elite_badge_label.outline_size = 8
		elite_badge_label.modulate = Color(0.88, 0.67, 0.32, 1.0)
		elite_badge_label.position = Vector3(0.0, 3.08, 0.0)
		elite_badge_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		visual_root.add_child(elite_badge_label)
		if boss_archetype != "omega":
			rally_warning_label = Label3D.new()
			rally_warning_label.name = "RallyWarning"
			rally_warning_label.text = "召集！"
			rally_warning_label.font_size = 74
			rally_warning_label.pixel_size = 0.005
			rally_warning_label.outline_size = 10
			rally_warning_label.modulate = Color(1.0, 0.38, 0.10, 0.0)
			rally_warning_label.position = Vector3(0.0, 3.62, 0.0)
			rally_warning_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			rally_warning_label.visible = false
			visual_root.add_child(rally_warning_label)

	if is_boss:
		boss_slam_warning_ring = MeshInstance3D.new()
		boss_slam_warning_ring.name = "BossSlamWarningRing"
		var ring_mesh := CylinderMesh.new()
		ring_mesh.top_radius = 3.55
		ring_mesh.bottom_radius = 3.55
		ring_mesh.height = 0.035
		ring_mesh.radial_segments = 48
		boss_slam_warning_ring.mesh = ring_mesh
		var ring_material := StandardMaterial3D.new()
		ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_material.albedo_color = Color(1.0, 0.13, 0.035, 0.25)
		ring_material.emission_enabled = true
		ring_material.emission = Color(1.0, 0.10, 0.02) * 0.48
		ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		boss_slam_warning_ring.material_override = ring_material
		boss_slam_warning_ring.position = Vector3(0.0, 0.045, 0.0)
		boss_slam_warning_ring.visible = false
		add_child(boss_slam_warning_ring)

		if boss_archetype == "omega":
			boss_acid_warning = _create_ground_hazard_disc("OmegaAcidWarning", 2.35, Color(0.18, 1.0, 0.46, 0.34), Color(0.12, 1.0, 0.38) * 0.62)
			boss_acid_pool = _create_ground_hazard_disc("OmegaAcidPool", 2.20, Color(0.10, 0.84, 0.42, 0.45), Color(0.08, 0.95, 0.38) * 0.72)
			boss_acid_warning.visible = false
			boss_acid_pool.visible = false


func _build_procedural_infected_model() -> void:
	# Grounded survival-horror proportions: adult-sized bodies, smaller heads,
	# worn clothing, desaturated skin and restrained facial details.
	var skin_color := Color(0.34, 0.40, 0.34)
	var shirt_color := base_body_color.darkened(0.30)
	var pants_color := Color(0.16, 0.19, 0.18)
	var shoe_color := Color(0.10, 0.12, 0.12)
	var accent_color := Color(0.43, 0.28, 0.16)
	if variant == "runner":
		skin_color = Color(0.38, 0.39, 0.31)
		shirt_color = Color(0.34, 0.29, 0.21)
		pants_color = Color(0.18, 0.17, 0.14)
		shoe_color = Color(0.11, 0.12, 0.11)
		accent_color = Color(0.62, 0.29, 0.13)
	elif variant == "brute":
		skin_color = Color(0.30, 0.38, 0.34)
		shirt_color = Color(0.27, 0.34, 0.30)
		pants_color = Color(0.13, 0.17, 0.16)
		shoe_color = Color(0.08, 0.10, 0.10)
		accent_color = Color(0.36, 0.27, 0.17)
	if boss_archetype == "omega":
		skin_color = Color(0.20, 0.34, 0.36)
		shirt_color = Color(0.08, 0.17, 0.20)
		pants_color = Color(0.07, 0.12, 0.14)
		shoe_color = Color(0.06, 0.10, 0.11)
		accent_color = Color(0.12, 0.40, 0.37)

	var skin := _make_material(skin_color, 0.96)
	var skin_shadow := _make_material(skin_color.darkened(0.38), 0.98)
	var shirt := _make_material(shirt_color, 0.94)
	body_material = shirt
	var shirt_shadow := _make_material(shirt_color.darkened(0.42), 0.98)
	var torn_fabric := _make_material(shirt_color.lightened(0.16), 0.98)
	var pants := _make_material(pants_color, 0.97)
	var shoe := _make_material(shoe_color, 0.82)
	var hardware := _make_material(Color(0.28, 0.31, 0.29), 0.42)
	var eye_socket := _make_material(Color(0.055, 0.070, 0.060), 0.99)
	var dead_eye := _make_material(Color(0.30, 0.22, 0.12), 0.48)
	var mouth := _make_material(Color(0.045, 0.035, 0.032), 0.99)
	var wound := _make_material(Color(0.19, 0.085, 0.065), 0.99)
	var warning_accent := _make_material(accent_color, 0.86)

	var torso_radius := 0.39 if variant == "brute" else (0.27 if variant == "runner" else 0.31)
	var torso_height := 1.08 if variant == "brute" else 1.00
	_add_capsule(visual_root, torso_radius, torso_height, Vector3(0.0, 1.10, 0.0), shirt)
	_add_sphere(visual_root, Vector3(0.0, 0.79, 0.025), Vector3(torso_radius * 1.72, 0.31, 0.31), shirt)
	_add_capsule(visual_root, 0.105, 0.28, Vector3(0.0, 1.57, 0.0), skin)

	# Small skull and sunken eyes replace the oversized friendly cartoon face.
	head_pivot = Node3D.new()
	head_pivot.name = "UndeadHead"
	head_pivot.position = Vector3(0.0, 1.72, -0.015)
	visual_root.add_child(head_pivot)
	_add_sphere(head_pivot, Vector3.ZERO, Vector3(0.38, 0.43, 0.35), skin)
	_add_sphere(head_pivot, Vector3(0.0, 0.31, 0.045), Vector3(0.37, 0.15, 0.31), shirt_shadow)
	for eye_x in [-0.125, 0.125]:
		_add_sphere(head_pivot, Vector3(eye_x, 0.075, -0.296), Vector3(0.112, 0.105, 0.065), eye_socket)
		_add_sphere(head_pivot, Vector3(eye_x, 0.068, -0.337), Vector3(0.043, 0.042, 0.020), dead_eye)
		_add_box(head_pivot, Vector3(0.17, 0.038, 0.055), Vector3(eye_x, 0.168, -0.298), skin_shadow)
	_add_sphere(head_pivot, Vector3(0.0, -0.025, -0.326), Vector3(0.085, 0.12, 0.085), skin)
	_add_box(head_pivot, Vector3(0.18, 0.045, 0.028), Vector3(0.0, -0.175, -0.321), mouth)
	_add_sphere(head_pivot, Vector3(0.0, -0.245, -0.205), Vector3(0.24, 0.105, 0.19), skin_shadow)
	_add_box(head_pivot, Vector3(0.105, 0.025, 0.018), Vector3(-0.205, -0.005, -0.285), wound)
	_add_box(head_pivot, Vector3(0.075, 0.020, 0.018), Vector3(0.205, -0.045, -0.292), wound)

	# Clothing is intentionally muted. Variant markings stay functional but
	# read as worn armbands, damaged protection and patient identifiers.
	variant_mark = null
	if variant == "runner":
		var runner_stripe := _add_box(visual_root, Vector3(0.075, 0.42, 0.035), Vector3(0.0, 1.12, -torso_radius - 0.025), warning_accent)
		runner_stripe.name = "RunnerIdentityStripe"
		var runner_mark := _add_box(visual_root, Vector3(0.21, 0.09, 0.035), Vector3(0.0, 1.38, -torso_radius - 0.03), shirt_shadow)
		runner_mark.name = "VariantIdentity"
		var runner_pack := _add_box(visual_root, Vector3(0.40, 0.46, 0.23), Vector3(0.0, 1.13, 0.25), shoe)
		runner_pack.name = "RunnerBackPack"
		var runner_pack_top := _add_box(visual_root, Vector3(0.30, 0.12, 0.22), Vector3(0.0, 1.39, 0.24), hardware)
		runner_pack_top.name = "RunnerPackFrame"
		variant_mark = runner_mark
	elif variant == "brute":
		var brute_armor := _make_material(Color(0.13, 0.17, 0.16), 0.52)
		var brute_left_pad := _add_sphere(visual_root, Vector3(-0.40, 1.38, 0.0), Vector3(0.31, 0.22, 0.30), brute_armor)
		brute_left_pad.name = "BruteShoulderLeft"
		_add_sphere(visual_root, Vector3(0.40, 1.38, 0.0), Vector3(0.31, 0.22, 0.30), brute_armor)
		var brute_plate := _add_box(visual_root, Vector3(0.58, 0.39, 0.075), Vector3(0.0, 1.13, -0.385), brute_armor)
		brute_plate.name = "VariantIdentity"
		_add_box(visual_root, Vector3(0.48, 0.045, 0.025), Vector3(0.0, 1.17, -0.429), warning_accent)
		var brute_belt := _add_box(visual_root, Vector3(0.66, 0.105, 0.10), Vector3(0.0, 0.74, -0.30), shirt_shadow)
		brute_belt.name = "BruteBelt"
		variant_mark = brute_plate
	else:
		var patient_id := _add_box(visual_root, Vector3(0.14, 0.18, 0.035), Vector3(-0.13, 1.20, -0.325), torn_fabric)
		patient_id.name = "VariantIdentity"
		var torn_panel := _add_box(visual_root, Vector3(0.20, 0.30, 0.035), Vector3(0.17, 0.91, -0.31), shirt_shadow)
		torn_panel.name = "TornUniformPanel"
		_add_box(visual_root, Vector3(0.11, 0.07, 0.025), Vector3(0.17, 0.77, -0.335), torn_fabric)
		variant_mark = patient_id

	# Boss mutation is restrained to a contained bio-organic core, not a toy suit.
	if boss_archetype == "omega":
		var omega_shell := _make_material(Color(0.055, 0.15, 0.18), 0.36)
		var omega_glow := _make_material(Color(0.10, 0.58, 0.48), 0.28, Color(0.06, 0.68, 0.50))
		var omega_violet := _make_material(Color(0.17, 0.22, 0.31), 0.42)
		var chest_core := _add_sphere(visual_root, Vector3(0.0, 1.12, -0.405), Vector3(0.24, 0.29, 0.065), omega_glow)
		chest_core.name = "OmegaCore"
		var core_ring := _add_sphere(visual_root, Vector3(0.0, 1.12, -0.382), Vector3(0.34, 0.39, 0.045), omega_shell)
		core_ring.name = "OmegaContainmentRing"
		for side in [-1.0, 1.0]:
			var shoulder_pod := _add_capsule(visual_root, 0.12, 0.48, Vector3(side * 0.55, 1.40, 0.12), omega_shell)
			shoulder_pod.rotation.z = side * -0.22
			var shoulder_light := _add_sphere(visual_root, Vector3(side * 0.55, 1.44, -0.045), Vector3(0.095, 0.14, 0.09), omega_glow)
			shoulder_light.name = "OmegaShoulderVial"
			var back_spine := _add_capsule(visual_root, 0.075, 0.70, Vector3(side * 0.30, 1.68, 0.34), omega_violet)
			back_spine.rotation.z = side * -0.40
		var crown_spike := _add_capsule(head_pivot, 0.075, 0.50, Vector3(0.0, 0.46, 0.05), omega_violet)
		crown_spike.rotation.z = -0.18
		for eye_x in [-0.125, 0.125]:
			_add_sphere(head_pivot, Vector3(eye_x, 0.068, -0.362), Vector3(0.040, 0.042, 0.020), omega_glow)
		var rear_vial := _add_capsule(visual_root, 0.095, 0.48, Vector3(0.0, 1.22, 0.42), omega_glow)
		rear_vial.name = "OmegaBackVial"

	# Long, jointed limbs preserve the existing walk and attack animation hooks.
	var arm_radius := 0.135 if variant == "brute" else 0.105
	left_arm = _make_limb_pivot(Vector3(-torso_radius - 0.035, 1.39, 0.0))
	right_arm = _make_limb_pivot(Vector3(torso_radius + 0.035, 1.39, 0.0))
	visual_root.add_child(left_arm)
	visual_root.add_child(right_arm)
	for arm in [left_arm, right_arm]:
		_add_sphere(arm, Vector3(0.0, -0.045, 0.0), Vector3(arm_radius * 2.2, 0.28, arm_radius * 2.1), shirt)
		_add_capsule(arm, arm_radius, 0.54, Vector3(0.0, -0.245, 0.0), shirt)
		_add_capsule(arm, arm_radius * 0.82, 0.46, Vector3(0.0, -0.62, -0.025), skin)
		_add_sphere(arm, Vector3(0.0, -0.875, -0.075), Vector3(0.145, 0.16, 0.14), skin)
	if variant == "runner":
		var runner_armband_material := _make_material(Color(0.56, 0.25, 0.12), 0.90)
		_add_box(left_arm, Vector3(0.21, 0.085, 0.19), Vector3(0.0, -0.47, -0.015), runner_armband_material)
	elif variant == "brute":
		var brute_forearm_guard := _make_material(Color(0.12, 0.16, 0.15), 0.48)
		_add_box(left_arm, Vector3(0.24, 0.16, 0.18), Vector3(0.0, -0.62, -0.025), brute_forearm_guard)
	else:
		_add_box(right_arm, Vector3(0.18, 0.085, 0.14), Vector3(0.0, -0.50, -0.015), torn_fabric)

	left_leg = _make_limb_pivot(Vector3(-0.15, 0.80, 0.0))
	right_leg = _make_limb_pivot(Vector3(0.15, 0.80, 0.0))
	visual_root.add_child(left_leg)
	visual_root.add_child(right_leg)
	var leg_radius := 0.145 if variant == "brute" else 0.115
	for leg in [left_leg, right_leg]:
		_add_capsule(leg, leg_radius, 0.52, Vector3(0.0, -0.12, 0.0), pants)
		_add_capsule(leg, leg_radius * 0.76, 0.42, Vector3(0.0, -0.50, 0.025), pants)
		_add_sphere(leg, Vector3(0.0, -0.70, -0.075), Vector3(0.16, 0.085, 0.27), shoe)
		_add_box(leg, Vector3(0.12, 0.025, 0.025), Vector3(0.0, -0.74, -0.20), hardware)

	# A small, worn chest marking keeps enemy classes identifiable at gameplay distance.
	var chest_mark := _add_box(visual_root, Vector3(0.12, 0.10, 0.025), Vector3(0.0, 1.28, -torso_radius - 0.035), warning_accent)
	chest_mark.name = "InfectedClassMark"


func _try_build_rigged_infected_model() -> bool:
	if not ResourceLoader.exists(RIGGED_ZOMBIE_MODEL_PATH):
		return false
	var model_scene := load(RIGGED_ZOMBIE_MODEL_PATH) as PackedScene
	if model_scene == null:
		push_warning("RIGGED_INFECTED_MODEL_UNAVAILABLE: using the procedural fallback")
		return false
	var instance := model_scene.instantiate() as Node3D
	if instance == null:
		push_warning("RIGGED_INFECTED_MODEL_INVALID: using the procedural fallback")
		return false

	instance.name = "RiggedZombieWalker"
	instance.rotation.y = PI
	var model_scale := 1.08 if variant == "brute" else (0.96 if variant == "runner" else 1.0)
	instance.scale = Vector3.ONE * model_scale
	visual_root.add_child(instance)
	rigged_model_instance = instance
	rigged_animation_player = instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not is_instance_valid(rigged_animation_player):
		instance.queue_free()
		rigged_model_instance = null
		return false

	var model_tint := Color(0.82, 0.90, 0.82)
	if variant == "runner":
		model_tint = Color(0.92, 0.84, 0.72)
	elif variant == "brute":
		model_tint = Color(0.80, 0.86, 0.84)
	if boss_archetype == "omega":
		model_tint = Color(0.74, 0.90, 0.92)
	var imported_meshes := instance.find_children("*", "MeshInstance3D", true, false)
	for mesh_node in imported_meshes:
		var mesh_instance := mesh_node as MeshInstance3D
		if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
			continue
		# Use Godot's default LOD bias so distant infected can use the
		# automatically generated GLB LODs. Nearby infected retain full detail.
		mesh_instance.lod_bias = 1.0
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var source_material := mesh_instance.get_active_material(surface_index)
			if source_material is StandardMaterial3D:
				var tinted_material := (source_material as StandardMaterial3D).duplicate() as StandardMaterial3D
				var original_color := tinted_material.albedo_color
				tinted_material.albedo_color = Color(
					original_color.r * model_tint.r,
					original_color.g * model_tint.g,
					original_color.b * model_tint.b,
					original_color.a
				)
				mesh_instance.set_surface_override_material(surface_index, tinted_material)

	for animation_name in ["Idle", "Walk", "Run"]:
		if rigged_animation_player.has_animation(animation_name):
			rigged_animation_player.get_animation(animation_name).loop_mode = Animation.LOOP_LINEAR
	rigged_model_active = true
	active_rigged_animation = ""
	_play_rigged_animation("Idle")
	return true


func _build_rigged_variant_identity() -> void:
	var class_color := Color(0.43, 0.28, 0.16)
	if variant == "runner":
		class_color = Color(0.58, 0.29, 0.14)
	elif variant == "brute":
		class_color = Color(0.18, 0.23, 0.21)
	elif boss_archetype == "omega":
		class_color = Color(0.12, 0.40, 0.36)
	var patch_material := _make_material(class_color, 0.90)
	var seam_material := _make_material(class_color.darkened(0.42), 0.96)
	variant_mark = _add_box(visual_root, Vector3(0.16, 0.12, 0.035), Vector3(0.10, 1.22, -0.31), patch_material)
	variant_mark.name = "VariantIdentity"

	if variant == "runner":
		var armband := _add_box(visual_root, Vector3(0.32, 0.095, 0.22), Vector3(-0.29, 1.40, 0.015), patch_material)
		armband.name = "RunnerWornArmBand"
	elif variant == "brute":
		for side in [-1.0, 1.0]:
			var guard := _add_sphere(visual_root, Vector3(side * 0.39, 1.43, 0.02), Vector3(0.25, 0.16, 0.27), seam_material)
			guard.name = "BruteWornShoulderGuard"
	else:
		var torn_panel := _add_box(visual_root, Vector3(0.20, 0.27, 0.025), Vector3(0.22, 0.93, -0.29), seam_material)
		torn_panel.name = "ShamblerTornUniform"

	if boss_archetype == "omega":
		var ring := _add_sphere(visual_root, Vector3(0.0, 1.14, -0.32), Vector3(0.30, 0.34, 0.045), seam_material)
		ring.name = "OmegaContainmentRing"
		var core_material := _make_material(Color(0.07, 0.34, 0.31), 0.38, Color(0.06, 0.34, 0.28))
		var vial_material := _make_material(Color(0.10, 0.48, 0.42), 0.28, Color(0.04, 0.35, 0.28))
		var core := _add_sphere(visual_root, Vector3(0.0, 1.14, -0.36), Vector3(0.17, 0.22, 0.035), core_material)
		core.name = "OmegaCore"
		for side in [-1.0, 1.0]:
			var shoulder_pod := _add_capsule(visual_root, 0.12, 0.48, Vector3(side * 0.48, 1.40, 0.12), seam_material)
			shoulder_pod.rotation.z = side * -0.22
			var shoulder_vial := _add_sphere(visual_root, Vector3(side * 0.50, 1.44, -0.045), Vector3(0.095, 0.14, 0.09), vial_material)
			shoulder_vial.name = "OmegaShoulderVial"
			var rear_spine := _add_capsule(visual_root, 0.075, 0.70, Vector3(side * 0.28, 1.68, 0.34), seam_material)
			rear_spine.rotation.z = side * -0.40
		var rear_vial := _add_capsule(visual_root, 0.095, 0.48, Vector3(0.0, 1.22, 0.42), vial_material)
		rear_vial.name = "OmegaBackVial"


func _play_rigged_animation(animation_name: String) -> void:
	if not rigged_model_active or not is_instance_valid(rigged_animation_player):
		return
	if not rigged_animation_player.has_animation(animation_name) or active_rigged_animation == animation_name:
		return
	rigged_animation_player.play(animation_name, 0.12)
	active_rigged_animation = animation_name


func _create_ground_hazard_disc(node_name: String, radius: float, tint: Color, glow: Color) -> MeshInstance3D:
	var disc := MeshInstance3D.new()
	disc.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.045
	mesh.radial_segments = 48
	disc.mesh = mesh
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = glow
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material_override = material
	disc.position.y = 0.045
	add_child(disc)
	return disc

func set_boss_unlocked(value: bool) -> void:
	if not is_boss or boss_unlocked == value:
		return
	boss_unlocked = value
	if boss_unlocked and is_instance_valid(game_manager) and game_manager.has_method("on_boss_activated"):
		game_manager.call("on_boss_activated", self)

func _update_boss_phase() -> void:
	if not is_boss or max_health <= 0:
		return
	var health_ratio := clampf(float(health) / float(max_health), 0.0, 1.0)
	var next_phase := 1
	if health_ratio <= 0.33:
		next_phase = 3
	elif health_ratio <= 0.66:
		next_phase = 2
	if next_phase == boss_phase:
		return
	boss_phase = next_phase
	if is_instance_valid(game_manager) and game_manager.has_method("on_boss_phase_changed"):
		game_manager.call("on_boss_phase_changed", self, boss_phase)

func _get_attack_start_range() -> float:
	if is_boss:
		return 2.75
	match variant:
		"runner":
			return 1.48
		"brute":
			return 1.62
		_:
			return 1.34

func _get_attack_reach() -> float:
	if is_boss:
		if boss_attack_kind == "acid":
			return 8.0
		return 7.2 if boss_attack_kind == "charge" else 4.35
	match variant:
		"runner":
			return 1.72
		"brute":
			return 2.02
		_:
			return 1.58

func _get_attack_windup_duration() -> float:
	if is_boss:
		if boss_attack_kind == "charge":
			return 1.02 if boss_phase < 3 else 0.86
		return 1.30 if boss_phase < 3 else 1.08
	match variant:
		"runner":
			return 0.28
		"brute":
			return 0.88
		_:
			return 0.55

func _get_attack_cooldown_duration() -> float:
	var base_cooldown := 1.52
	match variant:
		"runner":
			base_cooldown = 1.08
		"brute":
			base_cooldown = 2.10
	var profile := _get_difficulty_profile()
	var boss_phase_cooldown := 1.0
	if is_boss and boss_phase == 2:
		boss_phase_cooldown = 0.86
	elif is_boss and boss_phase >= 3:
		boss_phase_cooldown = 0.70
	return base_cooldown * float(profile["cooldown"]) * boss_phase_cooldown

func _begin_commander_rally() -> void:
	if not is_elite_commander or rally_windup > 0.0 or is_dying:
		return
	rally_windup = 1.25
	if is_instance_valid(rally_warning_label):
		rally_warning_label.visible = true
		rally_warning_label.scale = Vector3.ONE
	if is_instance_valid(game_manager) and game_manager.has_method("_set_feedback"):
		game_manager.call("_set_feedback", "精英感染者正在召集支援！攻擊隊長可打斷技能", 1.5)

func _cancel_commander_rally(show_feedback: bool = false) -> void:
	if rally_windup <= 0.0:
		return
	rally_windup = 0.0
	rally_cooldown = 2.8
	if is_instance_valid(rally_warning_label):
		rally_warning_label.visible = false
	if show_feedback and is_instance_valid(game_manager) and game_manager.has_method("on_commander_rally_interrupted"):
		game_manager.call("on_commander_rally_interrupted")

func _complete_commander_rally() -> void:
	rally_windup = 0.0
	rally_cooldown = 10.0
	if is_instance_valid(rally_warning_label):
		rally_warning_label.visible = false
	if is_instance_valid(game_manager) and game_manager.has_method("on_commander_rally"):
		game_manager.call("on_commander_rally", self)

func receive_rally_buff(duration: float, speed_multiplier: float = 1.18, damage_multiplier: float = 1.18) -> void:
	rally_buff_timer = maxf(rally_buff_timer, duration)
	rally_buff_speed_multiplier = maxf(rally_buff_speed_multiplier, speed_multiplier)
	rally_buff_damage_multiplier = maxf(rally_buff_damage_multiplier, damage_multiplier)

func _update_commander_rally(delta: float, distance_to_player: float) -> void:
	rally_buff_timer = maxf(0.0, rally_buff_timer - delta)
	if boss_archetype == "omega":
		return
	if rally_buff_timer <= 0.0:
		rally_buff_speed_multiplier = 1.0
		rally_buff_damage_multiplier = 1.0
	if not is_elite_commander:
		return
	if rally_windup > 0.0:
		rally_windup = maxf(0.0, rally_windup - delta)
		if is_instance_valid(rally_warning_label):
			var pulse := 1.0 + absf(sin(Time.get_ticks_msec() * 0.012)) * 0.18
			rally_warning_label.scale = Vector3.ONE * pulse
			rally_warning_label.modulate = Color(1.0, 0.36, 0.08, 1.0)
		if rally_windup <= 0.0:
			_complete_commander_rally()
		return
	rally_cooldown = maxf(0.0, rally_cooldown - delta)
	if rally_cooldown <= 0.0 and distance_to_player <= 14.0:
		_begin_commander_rally()

func _get_pack_slot_radius() -> float:
	match variant:
		"runner":
			return 1.30
		"brute":
			return 1.48
		_:
			return 1.18


func _get_approach_acceleration() -> float:
	match variant:
		"runner":
			return 12.0
		"brute":
			return 3.8
		_:
			return 6.5


func _get_braking_acceleration() -> float:
	match variant:
		"runner":
			return 10.0
		"brute":
			return 4.8
		_:
			return 7.5


func _get_variant_orbit_speed() -> float:
	return RUNNER_FLANK_ORBIT_SPEED if variant == "runner" else 0.0


func _get_pack_slot_target() -> Vector3:
	if not is_instance_valid(player):
		return global_position
	var slot_count := maxi(1, pack_slot_total)
	var slot_angle := TAU * float(pack_slot_index) / float(slot_count)
	if variant == "runner":
		slot_angle += runner_orbit_phase
	var ring_offset := Vector3(cos(slot_angle), 0.0, sin(slot_angle)) * _get_pack_slot_radius()
	return player.global_position + ring_offset


func _advance_variant_tactics(delta: float) -> void:
	if variant == "runner" and stagger_timer <= 0.0 and attack_windup <= 0.0:
		runner_orbit_phase = wrapf(runner_orbit_phase + RUNNER_FLANK_ORBIT_SPEED * delta, 0.0, TAU)

func _record_runtime_profile_sample(metric_name: String, started_usec: int) -> void:
	if not OS.has_feature("web") or not is_instance_valid(game_manager):
		return
	if game_manager.has_method("record_runtime_profile_sample"):
		game_manager.call("record_runtime_profile_sample", metric_name, Time.get_ticks_usec() - started_usec)


func _get_pack_separation_vector(delta: float) -> Vector3:
	if not OS.has_feature("web"):
		return _compute_pack_separation_vector(delta)
	var started_usec := Time.get_ticks_usec()
	var result := _compute_pack_separation_vector(delta)
	_record_runtime_profile_sample("infected_pack_separation", started_usec)
	return result


func _compute_pack_separation_vector(delta: float) -> Vector3:
	pack_separation_refresh_timer -= delta
	if pack_separation_refresh_timer > 0.0:
		return cached_pack_separation_vector
	pack_separation_refresh_timer = PACK_SEPARATION_REFRESH_INTERVAL
	cached_pack_separation_vector = Vector3.ZERO
	for candidate in get_tree().get_nodes_in_group("infected"):
		var other := candidate as CharacterBody3D
		if not is_instance_valid(other) or other == self or bool(other.get("is_dying")):
			continue
		var offset := global_position - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > 0.01 and distance < 1.12:
			cached_pack_separation_vector += offset.normalized() * ((1.12 - distance) / 1.12)
	return cached_pack_separation_vector

func _get_obstacle_query_exclusions() -> Array[RID]:
	# Group membership changes only when an enemy spawns or dies. Rebuild this
	# list occasionally instead of scanning the whole infected group for every
	# obstacle refresh performed by every enemy.
	if obstacle_exclusion_refresh_timer > 0.0 and not cached_obstacle_query_exclusions.is_empty():
		return cached_obstacle_query_exclusions
	cached_obstacle_query_exclusions.clear()
	cached_obstacle_query_exclusions.append(get_rid())
	if is_instance_valid(player):
		cached_obstacle_query_exclusions.append(player.get_rid())
	for candidate in get_tree().get_nodes_in_group("infected"):
		var other := candidate as CharacterBody3D
		if not is_instance_valid(other) or other == self or bool(other.get("is_dying")):
			continue
		cached_obstacle_query_exclusions.append(other.get_rid())
	obstacle_exclusion_refresh_timer = PACK_OBSTACLE_EXCLUSION_REFRESH_INTERVAL
	return cached_obstacle_query_exclusions


func _approach_ray_is_clear(ray_start: Vector3, ray_end: Vector3, exclusions: Array[RID]) -> bool:
	var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end, collision_mask, exclusions)
	query.collide_with_areas = false
	obstacle_ray_query_count += 1
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _is_approach_corridor_clear(direction: Vector3, ray_origin: Vector3, exclusions: Array[RID]) -> bool:
	var flat_direction := Vector3(direction.x, 0.0, direction.z)
	if flat_direction.length_squared() < 0.001:
		return false
	flat_direction = flat_direction.normalized()
	var ray_end := ray_origin + flat_direction * PACK_OBSTACLE_LOOKAHEAD
	# Most approaches are unobstructed. Check the center first and avoid the two
	# width probes entirely when the center already hits a wall.
	if not _approach_ray_is_clear(ray_origin, ray_end, exclusions):
		return false
	var lateral_direction := Vector3(-flat_direction.z, 0.0, flat_direction.x)
	var body_clearance := 0.36 if variant == "brute" else 0.28
	var left_origin := ray_origin + lateral_direction * body_clearance
	var right_origin := ray_origin - lateral_direction * body_clearance
	return (
		_approach_ray_is_clear(left_origin, left_origin + flat_direction * PACK_OBSTACLE_LOOKAHEAD, exclusions)
		and _approach_ray_is_clear(right_origin, right_origin + flat_direction * PACK_OBSTACLE_LOOKAHEAD, exclusions)
	)


func _get_obstacle_avoidance_direction(desired_direction: Vector3) -> Vector3:
	var desired := Vector3(desired_direction.x, 0.0, desired_direction.z)
	if desired.length_squared() < 0.001:
		return Vector3.ZERO
	desired = desired.normalized()
	if obstacle_avoidance_refresh_timer > 0.0 and cached_obstacle_avoidance_input.dot(desired) > 0.965:
		return cached_obstacle_avoidance_direction

	cached_obstacle_avoidance_input = desired
	# Enemies far outside the active encounter move using ordinary collision
	# resolution. Detailed wall probes begin near the player, where the path is
	# visible and route corrections matter.
	if is_instance_valid(player) and global_position.distance_squared_to(player.global_position) > PACK_OBSTACLE_ACTIVE_RADIUS * PACK_OBSTACLE_ACTIVE_RADIUS:
		obstacle_avoidance_refresh_timer = 0.65
		cached_obstacle_avoidance_direction = desired
		return desired

	obstacle_avoidance_refresh_timer = PACK_OBSTACLE_REFRESH_INTERVAL
	var ray_origin := global_position + Vector3.UP * 0.86
	var exclusions := _get_obstacle_query_exclusions()
	if _is_approach_corridor_clear(desired, ray_origin, exclusions):
		obstacle_avoidance_side = 0.0
		cached_obstacle_avoidance_direction = desired
		return desired

	# A blocked centerline is the only time alternate headings are tested.
	# Try the previous successful side first to avoid left/right oscillation;
	# each candidate is rejected after its center ray if the wall is still ahead.
	var candidate_angles: Array[float] = [0.52, -0.52, 0.92, -0.92]
	if obstacle_avoidance_side < 0.0:
		candidate_angles = [-0.52, 0.52, -0.92, 0.92]
	var best_direction := Vector3.ZERO
	var best_turn_side := obstacle_avoidance_side
	for angle in candidate_angles:
		var candidate := desired.rotated(Vector3.UP, angle).normalized()
		if not _is_approach_corridor_clear(candidate, ray_origin, exclusions):
			continue
		best_direction = candidate
		best_turn_side = signf(angle)
		break

	cached_obstacle_avoidance_direction = best_direction
	obstacle_avoidance_side = best_turn_side if best_direction.length_squared() > 0.001 else obstacle_avoidance_side
	return best_direction


func _get_group_attack_lane() -> String:
	if is_boss:
		return "boss"
	if variant == "brute":
		return "heavy"
	return "standard"


func _can_start_group_attack() -> bool:
	if not OS.has_feature("web"):
		return _can_start_group_attack_impl()
	var started_usec := Time.get_ticks_usec()
	var can_start := _can_start_group_attack_impl()
	_record_runtime_profile_sample("infected_attack_lane_scan", started_usec)
	return can_start


func _can_start_group_attack_impl() -> bool:
	# Standard infected coordinate with one another, while Brutes use a
	# separate heavy lane and bosses retain their own telegraphed attack cycle.
	var own_lane := _get_group_attack_lane()
	for candidate in get_tree().get_nodes_in_group("infected"):
		var other := candidate as CharacterBody3D
		if not is_instance_valid(other) or other == self or bool(other.get("is_dying")):
			continue
		if String(other.call("_get_group_attack_lane")) != own_lane:
			continue
		if float(other.get("attack_windup")) > 0.0 or float(other.get("attack_recovery_timer")) > 0.0:
			return false
	return true

func _begin_attack_windup() -> void:
	if is_dying or (is_boss and not boss_unlocked) or stagger_timer > 0.0 or attack_timer > 0.0 or attack_windup > 0.0 or not _can_start_group_attack():
		return
	if is_boss:
		if boss_archetype == "omega":
			if boss_phase == 1:
				boss_attack_kind = "acid"
			elif boss_phase == 2:
				boss_attack_kind = "charge"
			else:
				boss_attack_kind = "acid" if posmod(boss_special_cycle, 2) == 0 else "charge"
		elif boss_phase == 1:
			boss_attack_kind = "slam"
		elif boss_phase == 2:
			boss_attack_kind = "charge"
		else:
			boss_attack_kind = "slam" if posmod(boss_special_cycle, 2) == 0 else "charge"
		boss_special_cycle += 1
	attack_timer = _get_attack_cooldown_duration()
	attack_windup = _get_attack_windup_duration()
	attack_warning_phase = 0.0
	if is_instance_valid(attack_warning_label):
		if boss_archetype == "omega":
			attack_warning_label.text = "酸液！" if boss_attack_kind == "acid" else "突進！"
		else:
			attack_warning_label.text = ("震地！" if boss_attack_kind == "slam" else "衝鋒！") if is_boss else ("!!" if variant == "brute" else "!")
		attack_warning_label.visible = true
		attack_warning_label.scale = Vector3.ONE
	if is_instance_valid(boss_slam_warning_ring):
		boss_slam_warning_ring.visible = is_boss and boss_attack_kind == "slam"
		boss_slam_warning_ring.scale = Vector3.ONE * (1.16 if boss_phase >= 3 else 1.0)
	if boss_archetype == "omega" and boss_attack_kind == "acid" and is_instance_valid(player) and is_instance_valid(boss_acid_warning):
		boss_acid_target = Vector3(player.global_position.x, 0.055, player.global_position.z)
		boss_acid_warning.global_position = boss_acid_target
		boss_acid_warning.visible = true
	_play_attack_animation()

func _cancel_attack_windup() -> void:
	var was_winding_up := attack_windup > 0.0
	attack_windup = 0.0
	if was_winding_up:
		attack_recovery_timer = maxf(attack_recovery_timer, 0.12)
	if is_instance_valid(boss_slam_warning_ring):
		boss_slam_warning_ring.visible = false
	if is_instance_valid(boss_acid_warning):
		boss_acid_warning.visible = false
	if is_instance_valid(attack_warning_label):
		attack_warning_label.visible = false
	if is_instance_valid(attack_visual_tween):
		attack_visual_tween.kill()
	attack_animation_active = false
	if is_instance_valid(left_arm):
		left_arm.rotation.x = 0.0
	if is_instance_valid(right_arm):
		right_arm.rotation.x = 0.0

func _get_facing_yaw_to_direction(direction: Vector3) -> float:
	var horizontal := Vector3(direction.x, 0.0, direction.z)
	if horizontal.length_squared() <= 0.0001:
		return rotation.y
	# The imported zombie mesh is rotated 180 degrees to face local -Z.
	# This yaw keeps its visible front aligned with the target in all quadrants.
	return atan2(-horizontal.x, -horizontal.z)


func _get_attack_arc_dot_threshold() -> float:
	match variant:
		"runner":
			return cos(deg_to_rad(52.0))
		"brute":
			return cos(deg_to_rad(96.0))
		_:
			return cos(deg_to_rad(58.0))


func _is_player_inside_attack_arc(to_player: Vector3) -> bool:
	var horizontal_target := Vector3(to_player.x, 0.0, to_player.z)
	var forward := -global_basis.z
	forward.y = 0.0
	if horizontal_target.length_squared() <= 0.0001 or forward.length_squared() <= 0.0001:
		return false
	var facing_dot := forward.normalized().dot(horizontal_target.normalized())
	return facing_dot >= _get_attack_arc_dot_threshold()


func _resolve_attack() -> void:
	if is_instance_valid(attack_warning_label):
		attack_warning_label.visible = false
	if is_instance_valid(boss_slam_warning_ring):
		boss_slam_warning_ring.visible = false
	if is_boss:
		_resolve_boss_attack()
		return
	if not is_instance_valid(player) or int(player.get("health")) <= 0:
		return
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	if to_player.length() > _get_attack_reach():
		return
	if not _is_player_inside_attack_arc(to_player):
		# A missed swing still has a short recovery, but a flank or rear attack
		# cannot damage the player outside the infected's visible facing arc.
		attack_recovery_timer = maxf(attack_recovery_timer, 0.18)
		return
	# A short lane-local recovery window prevents same-role infected from
	# landing damage together, while the heavy Brute lane can overlap a
	# standard attack for a readable two-part group assault.
	attack_recovery_timer = 0.42
	if variant == "runner" and to_player.length_squared() > 0.01:
		var pounce := to_player.normalized() * 3.7
		velocity.x = pounce.x
		velocity.z = pounce.z
	var final_damage := attack_damage
	if rally_buff_timer > 0.0:
		final_damage = roundi(float(attack_damage) * rally_buff_damage_multiplier)
	player.call("take_damage", final_damage)

func _resolve_boss_attack() -> void:
	if not is_instance_valid(player) or int(player.get("health")) <= 0:
		return
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	attack_recovery_timer = 0.92
	var final_damage := attack_damage
	if rally_buff_timer > 0.0:
		final_damage = roundi(float(final_damage) * rally_buff_damage_multiplier)
	if boss_attack_kind == "acid" and boss_archetype == "omega":
		_spawn_omega_acid_pool()
		var omega_feedback := "實驗體 Ω 噴射腐蝕液！離開綠色警戒區！"
		if is_instance_valid(game_manager) and game_manager.has_method("_set_feedback"):
			game_manager.call("_set_feedback", omega_feedback, 2.0)
	elif boss_attack_kind == "slam":
		var slam_radius := 3.55 if boss_phase < 3 else 4.15
		if to_player.length() <= slam_radius:
			var slam_multiplier := 1.22 if boss_phase < 3 else 1.42
			player.call("take_damage", roundi(float(final_damage) * slam_multiplier))
			if is_instance_valid(game_manager) and game_manager.has_method("_set_feedback"):
				var boss_name := "實驗體 Ω" if boss_archetype == "omega" else "病房統領"
				game_manager.call("_set_feedback", "%s 的震地衝擊命中！下一次請離開警戒圈" % boss_name, 1.8)
		else:
			if is_instance_valid(game_manager) and game_manager.has_method("_set_feedback"):
				var boss_name := "實驗體 Ω" if boss_archetype == "omega" else "病房統領"
				game_manager.call("_set_feedback", "成功閃過 %s 的震地攻擊！" % boss_name, 1.5)
	else:
		if to_player.length_squared() > 0.01:
			boss_charge_direction = to_player.normalized()
			boss_charge_timer = 0.54 if boss_phase < 3 else 0.66
			boss_charge_hit = false
			if is_instance_valid(game_manager) and game_manager.has_method("_set_feedback"):
				var boss_name := "實驗體 Ω" if boss_archetype == "omega" else "病房統領"
				game_manager.call("_set_feedback", "%s 發動突進！向側面移動閃避" % boss_name, 1.5)
	boss_attack_kind = ""
	if is_instance_valid(boss_acid_warning):
		boss_acid_warning.visible = false

func get_weakpoint_world_position() -> Vector3:
	return to_global(Vector3(0.0, 1.12, -0.44))

func is_weakpoint_hit(world_position: Vector3) -> bool:
	if boss_archetype != "omega" or not is_boss:
		return false
	var local_hit := to_local(world_position)
	return absf(local_hit.x) <= 0.25 and local_hit.y >= 0.84 and local_hit.y <= 1.42 and local_hit.z <= -0.27 and local_hit.z >= -0.62

func _spawn_omega_acid_pool() -> void:
	if boss_archetype != "omega" or not is_instance_valid(boss_acid_pool):
		return
	boss_acid_pool.global_position = boss_acid_target
	boss_acid_pool.visible = true
	boss_acid_pool_timer = 4.2 if boss_phase < 3 else 5.2
	boss_acid_tick_timer = 0.0

func _update_omega_acid_pool(delta: float) -> void:
	if boss_archetype != "omega" or boss_acid_pool_timer <= 0.0:
		return
	boss_acid_pool_timer = maxf(0.0, boss_acid_pool_timer - delta)
	boss_acid_tick_timer = maxf(0.0, boss_acid_tick_timer - delta)
	if is_instance_valid(boss_acid_pool):
		var pulse := 1.0 + absf(sin(Time.get_ticks_msec() * 0.006)) * 0.055
		boss_acid_pool.scale = Vector3(pulse, 1.0, pulse)
		boss_acid_pool.visible = boss_acid_pool_timer > 0.0
	if boss_acid_pool_timer <= 0.0 or boss_acid_tick_timer > 0.0 or not is_instance_valid(player):
		return
	var player_offset := player.global_position - boss_acid_target
	player_offset.y = 0.0
	if player_offset.length() <= 2.02 and int(player.get("health")) > 0:
		var acid_damage := 7 if boss_phase < 3 else 10
		if player.has_method("take_acid_damage"):
			player.call("take_acid_damage", acid_damage)
		else:
			player.call("take_damage", acid_damage)
		boss_acid_tick_timer = 0.92
		if is_instance_valid(game_manager) and game_manager.has_method("_set_feedback"):
			game_manager.call("_set_feedback", "踩到 Ω 腐蝕液！離開綠色液池", 1.4)

func _play_attack_animation() -> void:
	if is_instance_valid(attack_visual_tween):
		attack_visual_tween.kill()
	attack_animation_active = true
	attack_animation_timer = 0.82 if variant == "brute" else (0.29 if variant == "runner" else 0.50)
	if rigged_model_active:
		_play_rigged_animation("Bite" if variant == "shambler" else "Attack")
		return
	attack_visual_tween = create_tween()
	if variant == "brute":
		attack_visual_tween.tween_property(right_arm, "rotation:x", -1.32, 0.38)
		attack_visual_tween.parallel().tween_property(left_arm, "rotation:x", -1.32, 0.38)
		attack_visual_tween.tween_property(right_arm, "rotation:x", 0.42, 0.14)
		attack_visual_tween.parallel().tween_property(left_arm, "rotation:x", 0.42, 0.14)
		attack_visual_tween.tween_property(right_arm, "rotation:x", 0.0, 0.30)
		attack_visual_tween.parallel().tween_property(left_arm, "rotation:x", 0.0, 0.30)
	elif variant == "runner":
		attack_visual_tween.tween_property(right_arm, "rotation:x", -1.55, 0.09)
		attack_visual_tween.tween_property(right_arm, "rotation:x", 0.0, 0.20)
	else:
		attack_visual_tween.tween_property(right_arm, "rotation:x", -1.20, 0.20)
		attack_visual_tween.tween_property(right_arm, "rotation:x", 0.0, 0.30)

func _update_attack_warning(delta: float) -> void:
	if not is_instance_valid(attack_warning_label) or attack_windup <= 0.0:
		return
	attack_warning_phase += delta * (15.0 if variant == "runner" else (7.5 if variant == "brute" else 10.0))
	var duration := maxf(0.01, _get_attack_windup_duration())
	var urgency := clampf(1.0 - attack_windup / duration, 0.0, 1.0)
	var pulse := 1.0 + absf(sin(attack_warning_phase)) * (0.12 + urgency * 0.22)
	attack_warning_label.scale = Vector3.ONE * pulse
	attack_warning_label.modulate = Color(1.0, lerpf(0.62, 0.12, urgency), 0.06, 0.88 + urgency * 0.12)
	if is_boss and is_instance_valid(boss_slam_warning_ring) and boss_slam_warning_ring.visible:
		var ring_pulse := 1.0 + (1.0 - urgency) * 0.08
		var phase_scale := 1.16 if boss_phase >= 3 else 1.0
		boss_slam_warning_ring.scale = Vector3(phase_scale * ring_pulse, 1.0, phase_scale * ring_pulse)
	if boss_archetype == "omega" and is_instance_valid(boss_acid_warning) and boss_acid_warning.visible:
		var acid_pulse := 1.0 + absf(sin(attack_warning_phase * 1.25)) * 0.12
		boss_acid_warning.scale = Vector3(acid_pulse, 1.0, acid_pulse)

func _should_animate_in_browser() -> bool:
	# Death reactions remain visible even when the camera looks elsewhere.
	if is_dying:
		return true
	var active_camera: Camera3D
	if is_instance_valid(game_manager):
		active_camera = game_manager.get("camera") as Camera3D
	if not is_instance_valid(active_camera):
		active_camera = get_viewport().get_camera_3d()
	if not is_instance_valid(active_camera):
		return true
	# Keep nearby threats animated for immediate combat readability. Outside
	# this small safety radius, only animate a rig that can actually be seen.
	if active_camera.global_position.distance_squared_to(global_position) <= BROWSER_ANIMATION_ALWAYS_ACTIVE_DISTANCE * BROWSER_ANIMATION_ALWAYS_ACTIVE_DISTANCE:
		return true
	var focus_point := global_position + Vector3.UP * 1.0
	if active_camera.is_position_behind(focus_point):
		return false
	var screen_position := active_camera.unproject_position(focus_point)
	return get_viewport().get_visible_rect().grow(140.0).has_point(screen_position)


func _update_browser_animation_lod(delta: float) -> void:
	if not OS.has_feature("web") or not rigged_model_active or not is_instance_valid(rigged_animation_player):
		return
	browser_animation_lod_timer -= delta
	if browser_animation_lod_timer > 0.0:
		return
	browser_animation_lod_timer = BROWSER_ANIMATION_LOD_INTERVAL
	var should_animate := _should_animate_in_browser()
	if browser_animation_active != should_animate:
		rigged_animation_player.set_process(should_animate)
		browser_animation_active = should_animate


func _process(delta: float) -> void:
	if not OS.has_feature("web"):
		_process_gameplay(delta)
		return
	var started_usec := Time.get_ticks_usec()
	_process_gameplay(delta)
	_record_runtime_profile_sample("infected_process", started_usec)


func _process_gameplay(delta: float) -> void:
	_update_browser_animation_lod(delta)
	# Web-safe lifecycle management: keep GDScript cleanup on the normal node
	# process path instead of dispatching native Tween.finished callbacks.
	if attack_animation_active:
		attack_animation_timer = maxf(0.0, attack_animation_timer - delta)
		if attack_animation_timer <= 0.0:
			attack_animation_active = false

	for index in range(headshot_callouts.size() - 1, -1, -1):
		var callout := headshot_callouts[index]
		var remaining := headshot_callout_timers[index] - delta
		if not is_instance_valid(callout):
			headshot_callouts.remove_at(index)
			headshot_callout_timers.remove_at(index)
		elif remaining <= 0.0:
			callout.queue_free()
			headshot_callouts.remove_at(index)
			headshot_callout_timers.remove_at(index)
		else:
			headshot_callout_timers[index] = remaining

	if is_dying and death_cleanup_timer >= 0.0:
		death_cleanup_timer = maxf(0.0, death_cleanup_timer - delta)
		if death_cleanup_timer <= 0.0:
			death_cleanup_timer = -1.0
			_browser_diagnostic_checkpoint("infected.death_cleanup:before_queue_free")
			queue_free()


func _physics_process(delta: float) -> void:
	if not OS.has_feature("web"):
		_physics_process_gameplay(delta)
		return
	var started_usec := Time.get_ticks_usec()
	_physics_process_gameplay(delta)
	_record_runtime_profile_sample("infected_physics", started_usec)


func _physics_process_gameplay(delta: float) -> void:
	if is_dying or not is_instance_valid(player) or int(player.get("health")) <= 0:
		_cancel_attack_windup()
		return

	_update_omega_acid_pool(delta)
	attack_timer = maxf(0.0, attack_timer - delta)
	stagger_timer = maxf(0.0, stagger_timer - delta)
	attack_recovery_timer = maxf(0.0, attack_recovery_timer - delta)
	obstacle_avoidance_refresh_timer = maxf(0.0, obstacle_avoidance_refresh_timer - delta)
	obstacle_exclusion_refresh_timer = maxf(0.0, obstacle_exclusion_refresh_timer - delta)
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var distance := to_player.length()
	if is_boss and not boss_unlocked:
		velocity.x = move_toward(velocity.x, 0.0, move_speed * 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * 8.0 * delta)
		if not is_on_floor():
			velocity.y -= gravity * delta
		else:
			velocity.y = 0.0
		move_and_slide()
		_animate_infected(delta)
		return
	_update_commander_rally(delta, distance)
	_advance_variant_tactics(delta)
	var attack_range := _get_attack_start_range()
	var current_move_speed := move_speed * (rally_buff_speed_multiplier if rally_buff_timer > 0.0 else 1.0)
	if is_boss and boss_phase == 2:
		current_move_speed *= 1.12
	elif is_boss and boss_phase >= 3:
		current_move_speed *= 1.24
	if is_boss and boss_charge_timer > 0.0:
		boss_charge_timer = maxf(0.0, boss_charge_timer - delta)
		var charge_speed := 9.0 if boss_phase < 3 else 10.6
		velocity.x = boss_charge_direction.x * charge_speed
		velocity.z = boss_charge_direction.z * charge_speed
		if not is_on_floor():
			velocity.y -= gravity * delta
		else:
			velocity.y = 0.0
		move_and_slide()
		if not boss_charge_hit and is_instance_valid(player) and player.global_position.distance_to(global_position) <= 1.55:
			var charge_damage := roundi(float(attack_damage) * (1.18 if boss_phase < 3 else 1.38))
			player.call("take_damage", charge_damage)
			boss_charge_hit = true
		if boss_charge_timer <= 0.0:
			velocity.x = 0.0
			velocity.z = 0.0
		_animate_infected(delta)
		return
	var pack_target := _get_pack_slot_target()
	var to_pack_slot := pack_target - global_position
	to_pack_slot.y = 0.0
	var slot_distance := to_pack_slot.length()

	if stagger_timer > 0.0:
		if attack_windup > 0.0:
			_cancel_attack_windup()
		velocity.x = move_toward(velocity.x, 0.0, move_speed * 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * 8.0 * delta)
	elif attack_windup > 0.0:
		# Once the warning starts, the infected commits to the strike rather
		# than sliding around. The player can still evade beyond its reach.
		velocity.x = move_toward(velocity.x, 0.0, move_speed * 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * 8.0 * delta)
	elif distance > attack_range or slot_distance > 0.38:
		# Each infected claims a different point around the player instead of
		# following the same straight line. Nearby bodies gently push apart.
		var approach_direction := to_pack_slot.normalized()
		var separation := _get_pack_separation_vector(delta)
		if separation.length_squared() > 0.0001:
			approach_direction = (approach_direction + separation * 1.15).normalized()
		var safe_approach_direction := _get_obstacle_avoidance_direction(approach_direction)
		if safe_approach_direction.length_squared() > 0.001:
			approach_direction = safe_approach_direction
		else:
			# Do not keep pushing into a fully blocked corner; stop briefly and
			# re-evaluate the nearby opening on the next obstacle refresh.
			approach_direction = Vector3.ZERO
		var desired_velocity := approach_direction * current_move_speed
		var approach_acceleration := _get_approach_acceleration()
		velocity.x = move_toward(velocity.x, desired_velocity.x, approach_acceleration * delta)
		velocity.z = move_toward(velocity.z, desired_velocity.z, approach_acceleration * delta)
		if distance > 0.05:
			rotation.y = lerp_angle(rotation.y, _get_facing_yaw_to_direction(to_player), 7.0 * delta)
	else:
		var braking_acceleration := _get_braking_acceleration()
		velocity.x = move_toward(velocity.x, 0.0, braking_acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, braking_acceleration * delta)
		rotation.y = lerp_angle(rotation.y, _get_facing_yaw_to_direction(to_player), 9.0 * delta)
		if attack_timer <= 0.0:
			# _begin_attack_windup performs the shared-lane gate itself; avoid
			# scanning the entire infected group a second time on success.
			_begin_attack_windup()

	if attack_windup > 0.0:
		if distance > _get_attack_reach():
			_cancel_attack_windup()
		else:
			attack_windup = maxf(0.0, attack_windup - delta)
			if attack_windup <= 0.0:
				_resolve_attack()
	_update_attack_warning(delta)

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	_animate_infected(delta)

func _animate_infected(delta: float) -> void:
	if not is_instance_valid(visual_root):
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if rigged_model_active:
		var desired_animation := "Idle"
		if stagger_timer > 0.0:
			desired_animation = "Hit"
		elif attack_animation_active:
			desired_animation = "Bite" if variant == "shambler" else "Attack"
		elif horizontal_speed > 1.80:
			desired_animation = "Run"
		elif horizontal_speed > 0.12:
			desired_animation = "Walk"
		_play_rigged_animation(desired_animation)
		return
	if horizontal_speed > 0.12:
		walk_phase += delta * (10.0 if variant == "runner" else 6.0)
	var stride := sin(walk_phase) * minf(0.58, horizontal_speed * 0.32)
	if is_instance_valid(left_leg):
		left_leg.rotation.x = stride
	if is_instance_valid(right_leg):
		right_leg.rotation.x = -stride
	if is_instance_valid(left_arm) and stagger_timer <= 0.0 and not attack_animation_active:
		left_arm.rotation.x = -stride * 0.7
	if is_instance_valid(right_arm) and stagger_timer <= 0.0 and not attack_animation_active:
		right_arm.rotation.x = stride * 0.7
	if is_instance_valid(head_pivot):
		head_pivot.rotation.z = sin(walk_phase * 0.5) * 0.045

func _get_hit_reaction_profile(headshot: bool = false) -> Dictionary:
	var reaction_rotation := Vector3.ZERO
	var reaction_scale := Vector3.ONE
	var duration := 0.20
	match variant:
		"runner":
			reaction_rotation = Vector3(-0.16, 0.0, -0.10)
			reaction_scale = Vector3(0.92, 1.08, 0.94)
		"brute":
			reaction_rotation = Vector3(0.08, 0.0, 0.15)
			reaction_scale = Vector3(1.10, 0.88, 1.08)
			duration = 0.30
		_:
			reaction_rotation = Vector3(0.02, 0.0, -0.19)
			reaction_scale = Vector3(1.04, 0.94, 1.04)
	if rigged_model_active:
		reaction_scale = Vector3.ONE
	if headshot:
		reaction_rotation *= 1.45
		reaction_scale *= Vector3(1.02, 0.96, 1.02)
		duration += 0.08
	return {"rotation": reaction_rotation, "scale": reaction_scale, "duration": duration}

func _play_hit_reaction(headshot: bool) -> void:
	if not is_instance_valid(visual_root):
		return
	if rigged_model_active:
		_play_rigged_animation("Hit")
	if is_instance_valid(hit_reaction_tween):
		hit_reaction_tween.kill()
	var profile := _get_hit_reaction_profile(headshot)
	visual_root.rotation = profile["rotation"]
	visual_root.scale = profile["scale"]
	hit_reaction_tween = create_tween()
	hit_reaction_tween.set_parallel(true)
	hit_reaction_tween.tween_property(visual_root, "rotation", Vector3.ZERO, float(profile["duration"])).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	hit_reaction_tween.tween_property(visual_root, "scale", Vector3.ONE, float(profile["duration"])).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _browser_diagnostic_checkpoint(label: String) -> void:
	if not OS.has_feature("web"):
		return
	var encoded_label := JSON.stringify(label)
	JavaScriptBridge.eval("window.QZDiag && window.QZDiag.checkpoint(%s)" % encoded_label, true)


func take_hit(damage: int, headshot: bool = false) -> void:
	_browser_diagnostic_checkpoint("infected.take_hit:begin")
	if is_dying or (is_boss and not boss_unlocked):
		return
	health -= damage
	_browser_diagnostic_checkpoint("infected.take_hit:after_health_change")
	if is_boss:
		_update_boss_phase()
		if is_instance_valid(game_manager) and game_manager.has_method("on_boss_health_changed"):
			game_manager.call("on_boss_health_changed", self)
	if attack_windup > 0.0:
		_cancel_attack_windup()
	if rally_windup > 0.0:
		_cancel_commander_rally(true)
	stagger_timer = 0.46 if headshot else 0.24
	_browser_diagnostic_checkpoint("infected.take_hit:before_hit_reaction")
	_play_hit_reaction(headshot)
	_browser_diagnostic_checkpoint("infected.take_hit:after_hit_reaction")
	if headshot:
		_browser_diagnostic_checkpoint("infected.take_hit:before_headshot_callout")
		_show_headshot_callout()
		_browser_diagnostic_checkpoint("infected.take_hit:after_headshot_callout")
		if is_instance_valid(head_pivot):
			_browser_diagnostic_checkpoint("infected.take_hit:before_head_tween")
			var head_reaction := create_tween()
			_browser_diagnostic_checkpoint("infected.take_hit:after_head_tween_create")
			head_pivot.rotation.x = -0.32
			head_reaction.tween_property(head_pivot, "rotation:x", 0.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var away := global_position - (player.global_position if is_instance_valid(player) else global_position + Vector3.BACK)
	away.y = 0.0
	if away.length_squared() > 0.01:
		away = away.normalized()
		velocity.x = away.x * (3.4 if variant != "brute" else 2.0)
		velocity.z = away.z * (3.4 if variant != "brute" else 2.0)
	if is_instance_valid(body_material):
		if is_instance_valid(body_flash_tween):
			body_flash_tween.kill()
		body_material.albedo_color = Color(1.0, 0.68, 0.18) if headshot else Color(0.8, 0.18, 0.12)
		_browser_diagnostic_checkpoint("infected.take_hit:before_flash_tween")
		body_flash_tween = create_tween()
		_browser_diagnostic_checkpoint("infected.take_hit:after_flash_tween_create")
		body_flash_tween.tween_property(body_material, "albedo_color", base_body_color, 0.26 if headshot else 0.22)
	if health <= 0:
		_browser_diagnostic_checkpoint("infected.take_hit:before_die")
		_die()
		_browser_diagnostic_checkpoint("infected.take_hit:after_die")

func _get_death_animation_profile() -> Dictionary:
	match variant:
		"runner":
			return {
				"rotation": Vector3(-1.30, 0.0, -0.12),
				"position": Vector3(0.0, -0.24, -0.10),
				"scale": Vector3(0.94, 0.78, 0.96),
				"duration": 0.46
			}
		"brute":
			return {
				"rotation": Vector3(0.12, 0.0, 1.28),
				"position": Vector3(0.0, -0.36, 0.0),
				"scale": Vector3(1.08, 0.76, 0.94),
				"duration": 0.92
			}
		_:
			return {
				"rotation": Vector3(0.04, 0.0, -1.22),
				"position": Vector3(0.0, -0.30, 0.0),
				"scale": Vector3(0.96, 0.80, 0.96),
				"duration": 0.62
			}

func _die() -> void:
	_browser_diagnostic_checkpoint("infected.die:begin")
	if is_dying:
		return
	is_dying = true
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(collision_shape):
		collision_shape.set_deferred("disabled", true)
	if is_instance_valid(head_collision_shape):
		head_collision_shape.set_deferred("disabled", true)
	_cancel_attack_windup()
	_cancel_commander_rally(false)
	if is_instance_valid(hit_reaction_tween):
		hit_reaction_tween.kill()
	if is_instance_valid(body_flash_tween):
		body_flash_tween.kill()
	if is_instance_valid(attack_visual_tween):
		attack_visual_tween.kill()
	attack_animation_active = false
	attack_animation_timer = 0.0
	if rigged_model_active:
		rigged_animation_player.set_process(true)
		browser_animation_active = true
		_play_rigged_animation("Death")
	_browser_diagnostic_checkpoint("infected.die:before_game_manager_callback")
	if game_manager and game_manager.has_method("on_infected_killed"):
		game_manager.call("on_infected_killed", self)
	if is_boss and is_instance_valid(game_manager) and game_manager.has_method("on_boss_defeated"):
		game_manager.call("on_boss_defeated", self)
	_browser_diagnostic_checkpoint("infected.die:after_game_manager_callback")
	if is_instance_valid(visual_root):
		var profile := _get_death_animation_profile()
		_browser_diagnostic_checkpoint("infected.die:before_death_tween_create")
		death_tween = create_tween()
		_browser_diagnostic_checkpoint("infected.die:after_death_tween_create")
		death_tween.set_parallel(true)
		var fall_duration := float(profile["duration"])
		death_tween.tween_property(visual_root, "rotation", profile["rotation"], fall_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		death_tween.tween_property(visual_root, "position", profile["position"], fall_duration)
		death_tween.tween_property(visual_root, "scale", profile["scale"], fall_duration)
		if is_instance_valid(left_arm) and is_instance_valid(right_arm):
			if variant == "brute":
				death_tween.tween_property(left_arm, "rotation:z", 0.62, fall_duration * 0.72)
				death_tween.tween_property(right_arm, "rotation:z", -0.62, fall_duration * 0.72)
			else:
				death_tween.tween_property(left_arm, "rotation:x", -1.0, fall_duration * 0.72)
				death_tween.tween_property(right_arm, "rotation:x", -1.0, fall_duration * 0.72)
		death_cleanup_timer = fall_duration + 0.35
		set_process(true)
		_browser_diagnostic_checkpoint("infected.die:death_cleanup_timer_started")
	else:
		queue_free()

func _show_headshot_callout() -> void:
	_browser_diagnostic_checkpoint("infected.headshot_callout:begin")
	if not is_instance_valid(visual_root):
		return
	var callout := Label3D.new()
	callout.name = "HeadshotCallout"
	callout.text = "爆頭！"
	callout.font_size = 44
	callout.pixel_size = 0.004
	callout.outline_size = 8
	callout.modulate = Color(1.0, 0.82, 0.30, 1.0)
	callout.position = Vector3(0.0, 2.48, 0.0)
	callout.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	visual_root.add_child(callout)
	_browser_diagnostic_checkpoint("infected.headshot_callout:before_tween_create")
	var rise_tween := create_tween()
	_browser_diagnostic_checkpoint("infected.headshot_callout:after_tween_create")
	rise_tween.set_parallel(true)
	rise_tween.tween_property(callout, "position:y", 3.22, 0.58)
	rise_tween.tween_property(callout, "modulate", Color(1.0, 0.82, 0.30, 0.0), 0.58)
	headshot_callouts.append(callout)
	headshot_callout_timers.append(0.66)
	_browser_diagnostic_checkpoint("infected.headshot_callout:cleanup_timer_started")


func _make_material(color: Color, roughness: float = 0.85, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	if emission != Color.BLACK:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = 1.8
	return material

func _make_limb_pivot(position: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = position
	return pivot

func _add_box(parent: Node3D, size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = position
	node.material_override = material
	parent.add_child(node)
	return node

func _add_sphere(parent: Node3D, position: Vector3, scale_value: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	node.mesh = mesh
	node.position = position
	node.scale = scale_value
	node.material_override = material
	parent.add_child(node)
	return node

func _add_capsule(parent: Node3D, radius: float, height: float, position: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	node.mesh = mesh
	node.position = position
	node.material_override = material
	parent.add_child(node)
	return node
