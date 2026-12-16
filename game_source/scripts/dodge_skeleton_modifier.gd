extends SkeletonModifier3D

const ROLL_AXIS := Vector3(0.0, 0.0, -1.0)
const HINGE_AXIS := Vector3(1.0, 0.0, 0.0)

var dodge_progress: float = 0.0
var dodge_roll_sign: float = 1.0
var last_applied_strength: float = 0.0
var _bone_indices: Dictionary = {}


func _ready() -> void:
	_cache_bone_indices()


func _validate_bone_names() -> void:
	_cache_bone_indices()


func _skeleton_changed(_old_skeleton: Skeleton3D, _new_skeleton: Skeleton3D) -> void:
	_cache_bone_indices()


func set_dodge_state(progress: float, roll_sign: float) -> void:
	dodge_progress = clampf(progress, 0.0, 1.0)
	dodge_roll_sign = -1.0 if roll_sign < 0.0 else 1.0
	last_applied_strength = sin(dodge_progress * PI)
	active = last_applied_strength > 0.001


func get_cached_bone_count() -> int:
	return _bone_indices.size()


func _cache_bone_indices() -> void:
	_bone_indices.clear()
	var skeleton := get_skeleton()
	if not is_instance_valid(skeleton):
		return
	for bone_name in [
		"Hips",
		"Spine",
		"Spine01",
		"Spine02",
		"Head",
		"LeftArm",
		"RightArm",
		"LeftForeArm",
		"RightForeArm",
		"LeftUpLeg",
		"RightUpLeg",
		"LeftLeg",
		"RightLeg"
	]:
		var bone_index := skeleton.find_bone(bone_name)
		if bone_index >= 0:
			_bone_indices[bone_name] = bone_index


func _process_modification_with_delta(_delta: float) -> void:
	if last_applied_strength <= 0.001:
		return
	var skeleton := get_skeleton()
	if not is_instance_valid(skeleton):
		return
	if _bone_indices.is_empty():
		_cache_bone_indices()
	var strength := last_applied_strength
	var roll := dodge_roll_sign * strength

	# Roll the pelvis and upper body around the survivor's forward axis.
	_apply_rotation(skeleton, "Hips", ROLL_AXIS, roll * 0.78)
	_apply_rotation(skeleton, "Spine", ROLL_AXIS, roll * -0.18)
	_apply_rotation(skeleton, "Spine01", ROLL_AXIS, roll * 0.35)
	_apply_rotation(skeleton, "Spine02", ROLL_AXIS, roll * 0.66)
	_apply_rotation(skeleton, "Head", ROLL_AXIS, roll * -0.16)

	# Fold the torso forward and tuck the knees to make the evasive movement
	# read as a compact shoulder roll rather than a rigid sideways lean.
	_apply_rotation(skeleton, "Hips", HINGE_AXIS, -0.12 * strength)
	_apply_rotation(skeleton, "Spine", HINGE_AXIS, -0.22 * strength)
	_apply_rotation(skeleton, "Spine01", HINGE_AXIS, -0.24 * strength)
	_apply_rotation(skeleton, "Spine02", HINGE_AXIS, -0.14 * strength)
	_apply_rotation(skeleton, "LeftUpLeg", HINGE_AXIS, -0.38 * strength)
	_apply_rotation(skeleton, "RightUpLeg", HINGE_AXIS, -0.38 * strength)
	_apply_rotation(skeleton, "LeftLeg", HINGE_AXIS, 0.76 * strength)
	_apply_rotation(skeleton, "RightLeg", HINGE_AXIS, 0.76 * strength)

	# Bend both forearms in toward the chest while the body passes through the roll.
	_apply_rotation(skeleton, "LeftForeArm", HINGE_AXIS, 0.52 * strength)
	_apply_rotation(skeleton, "RightForeArm", HINGE_AXIS, 0.52 * strength)


func _apply_rotation(skeleton: Skeleton3D, bone_name: String, axis: Vector3, angle: float) -> void:
	if absf(angle) < 0.0001 or not _bone_indices.has(bone_name):
		return
	var bone_index: int = int(_bone_indices[bone_name])
	var pose_rotation: Quaternion = skeleton.get_bone_pose_rotation(bone_index)
	var rotation_delta := Quaternion(axis, angle)
	skeleton.set_bone_pose_rotation(bone_index, pose_rotation * rotation_delta)
