extends Area3D

@export var supply_type: String = "ammo"
@export var amount: int = 24
@export var pickup_radius: float = 2.25
@export var auto_collect: bool = true

var game_manager: Node
var visual_root: Node3D
var bob_time: float = 0.0
var collected: bool = false
var full_notice_shown: bool = false

func _ready() -> void:
	add_to_group("pickups")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	var trigger := CollisionShape3D.new()
	var trigger_shape := SphereShape3D.new()
	trigger_shape.radius = 1.9
	trigger.shape = trigger_shape
	trigger.position.y = 0.55
	add_child(trigger)

	visual_root = Node3D.new()
	visual_root.position.y = 0.58
	add_child(visual_root)
	if supply_type == "medkit":
		_build_medkit()
	elif supply_type == "pulse_rifle":
		_build_pulse_rifle_pickup()
	elif supply_type == "acid_suit":
		_build_acid_suit_pickup()
	else:
		_build_ammo_cache()
	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	if collected:
		return
	if is_instance_valid(visual_root):
		bob_time += delta
		visual_root.rotation.y += delta * 0.75
		visual_root.position.y = 0.58 + sin(bob_time * 2.4) * 0.10

	# Standard supplies are collected automatically. Rare Chapter 2 equipment
	# must be explicitly interacted with so it cannot be scooped up during a
	# nearby mission-object interaction.
	if not auto_collect:
		return
	for player_node in get_tree().get_nodes_in_group("player"):
		if not player_node is Node3D:
			continue
		var player_position: Vector3 = (player_node as Node3D).global_position
		var horizontal_distance := Vector2(player_position.x - global_position.x, player_position.z - global_position.z).length()
		var vertical_distance := absf(player_position.y - global_position.y)
		if horizontal_distance <= pickup_radius and vertical_distance <= 1.8:
			try_collect_from_player(player_node)
			break

func _build_medkit() -> void:
	var white := _material(Color(0.82, 0.84, 0.78), Color(0.10, 0.10, 0.08))
	var red := _material(Color(0.72, 0.12, 0.10), Color(0.42, 0.035, 0.02))
	_add_box("Kit case", Vector3(0.72, 0.40, 0.58), Vector3.ZERO, white)
	_add_box("Cross vertical", Vector3(0.15, 0.48, 0.08), Vector3(0.0, 0.0, -0.30), red)
	_add_box("Cross horizontal", Vector3(0.40, 0.15, 0.08), Vector3(0.0, 0.0, -0.30), red)
	_add_label("FIRST AID", Color(1.0, 0.78, 0.72))
	_add_glow(Color(0.95, 0.18, 0.14))

func _build_ammo_cache() -> void:
	var green := _material(Color(0.25, 0.34, 0.27), Color(0.045, 0.08, 0.04))
	var brass := _material(Color(0.75, 0.58, 0.25), Color(0.20, 0.11, 0.025), true)
	_add_box("Ammo case", Vector3(0.78, 0.42, 0.62), Vector3.ZERO, green)
	for index in range(3):
		var bullet := MeshInstance3D.new()
		var bullet_mesh := CylinderMesh.new()
		bullet_mesh.top_radius = 0.065
		bullet_mesh.bottom_radius = 0.065
		bullet_mesh.height = 0.34
		bullet.mesh = bullet_mesh
		bullet.material_override = brass
		bullet.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		bullet.position = Vector3(-0.22 + index * 0.22, 0.34, 0.0)
		visual_root.add_child(bullet)
	_add_label("PISTOL AMMO" if supply_type == "pistol_ammo" else "SHOTGUN AMMO", Color(0.93, 0.84, 0.58))
	_add_glow(Color(0.70, 0.80, 0.32))

func _build_pulse_rifle_pickup() -> void:
	var receiver := _material(Color(0.035, 0.09, 0.13), Color(0.05, 0.45, 0.72), true)
	var energy := _material(Color(0.16, 0.88, 0.96), Color(0.12, 0.95, 1.0))
	_add_box("Pulse rifle case", Vector3(0.82, 0.30, 0.54), Vector3.ZERO, receiver)
	_add_box("Energy rail", Vector3(0.12, 0.10, 0.68), Vector3(0.0, 0.19, -0.04), energy)
	_add_box("Emitter", Vector3(0.22, 0.12, 0.12), Vector3(0.0, 0.04, -0.34), energy)
	_add_label("電磁步槍  /  EMP", Color(0.52, 0.95, 1.0))
	_add_glow(Color(0.12, 0.78, 1.0))

func _build_acid_suit_pickup() -> void:
	var shell := _material(Color(0.10, 0.22, 0.27), Color(0.035, 0.18, 0.20), true)
	var seal := _material(Color(0.22, 0.88, 0.76), Color(0.08, 0.85, 0.70))
	_add_box("Suit module case", Vector3(0.70, 0.48, 0.46), Vector3.ZERO, shell)
	_add_box("Protection seal", Vector3(0.42, 0.31, 0.08), Vector3(0.0, 0.04, -0.25), seal)
	_add_box("Shield core", Vector3(0.12, 0.24, 0.10), Vector3(0.0, 0.04, -0.31), seal)
	_add_label("防腐蝕模組  /  ACID GUARD", Color(0.55, 1.0, 0.82))
	_add_glow(Color(0.14, 0.95, 0.72))

func _material(color: Color, emission_color: Color, metallic: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.5
	material.metallic = 0.35 if metallic else 0.0
	material.emission_enabled = emission_color != Color.BLACK
	material.emission = emission_color
	return material

func _add_box(item_name: String, size: Vector3, local_position: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = local_position
	mesh_instance.material_override = material
	mesh_instance.name = item_name
	visual_root.add_child(mesh_instance)

func _add_label(value: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = value
	label.position = Vector3(0.0, 0.72, 0.0)
	label.font_size = 30
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = color
	label.outline_size = 5
	label.pixel_size = 0.004
	visual_root.add_child(label)

func _add_glow(color: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 0.65
	light.omni_range = 2.5
	visual_root.add_child(light)

func _on_body_entered(body: Node3D) -> void:
	if auto_collect:
		try_collect_from_player(body)


func try_collect_from_player(body: Node) -> void:
	if collected or not is_instance_valid(body):
		return
	if not body.is_in_group("player") or not body.has_method("apply_supply"):
		return

	# Do not waste a kit or shells. Give one clear notice while the player
	# remains inside range, instead of repeatedly spamming the HUD each frame.
	var resource_full := false
	var notice := ""
	if supply_type == "medkit" and is_instance_valid(game_manager) and int(game_manager.get("inventory_medkits")) >= 5:
		resource_full = true
		notice = "BACKPACK FULL — MEDKIT LIMIT 5"
	elif supply_type == "ammo" and int(body.get("reserve_ammo")) >= 48:
		resource_full = true
		notice = "SHELL RESERVE FULL"
	elif supply_type == "pistol_ammo" and int(body.get("pistol_reserve_ammo")) >= 72:
		resource_full = true
		notice = "PISTOL AMMO FULL"
	elif supply_type == "pulse_rifle" and bool(body.get("has_pulse_rifle")):
		resource_full = true
		notice = "電磁步槍已取得"
	elif supply_type == "acid_suit" and bool(body.get("has_acid_suit")):
		resource_full = true
		notice = "防腐蝕模組已裝備"

	if resource_full:
		if not full_notice_shown:
			full_notice_shown = true
			if is_instance_valid(game_manager) and game_manager.has_method("on_player_reload_feedback"):
				game_manager.call("on_player_reload_feedback", notice)
		return

	full_notice_shown = false
	var accepted: bool = false
	if supply_type == "medkit" and is_instance_valid(game_manager) and game_manager.has_method("on_supply_collected"):
		accepted = bool(game_manager.call("on_supply_collected", supply_type, amount))
	else:
		accepted = bool(body.call("apply_supply", supply_type, amount))
	if not accepted:
		return

	collected = true
	monitoring = false
	set_deferred("monitoring", false)
	remove_from_group("pickups")
	queue_free()
